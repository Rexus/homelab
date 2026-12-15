// Read-only projection through the official SysML AST. No source-pattern parser or policy arithmetic.
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.*;
import com.google.gson.*;
import org.eclipse.emf.ecore.resource.Resource;
import org.omg.sysml.interactive.SysMLInteractive;
import org.omg.sysml.execution.expressions.ExpressionEvaluator;
import org.omg.sysml.lang.sysml.*;
import org.omg.sysml.util.FeatureUtil;

public class InspectConfiguration {
    static Map<String,Object> symbol(Feature feature) {
        if (feature == null || feature.eIsProxy() || feature.getQualifiedName() == null)
            throw new IllegalArgumentException("Unresolved or unnamed native feature");
        var result = new LinkedHashMap<String,Object>();
        result.put("name", feature.getQualifiedName());
        result.put("id", feature.getDeclaredShortName());
        result.put("kind", feature.eClass().getName());
        return result;
    }

    static List<Map<String,Object>> chain(Feature feature) {
        var items = feature.getChainingFeature();
        return (items.isEmpty() ? List.of(feature) : items).stream().map(InspectConfiguration::symbol).toList();
    }

    static Feature feature(Type owner, String name) {
        var matches = owner.getFeature().stream().filter(f -> name.equals(f.effectiveName())).toList();
        if (matches.size() != 1) throw new IllegalArgumentException("Missing/ambiguous native feature " + name);
        return matches.getFirst();
    }

    static List<Map<String,Object>> ownerChain(SysMLInteractive engine, String selector) {
        // These are bounded technical QName selectors, not tokens read from model source.
        var result = new ArrayList<Map<String,Object>>();
        String prefix = "";
        for (var segment : selector.split("::")) {
            prefix = prefix.isEmpty() ? segment : prefix + "::" + segment;
            var selected = engine.resolve(prefix);
            if (selected instanceof Feature feature) result.add(symbol(feature));
        }
        if (result.isEmpty()) throw new IllegalArgumentException("No native selected occurrence context");
        return result;
    }

    static Feature contextual(Type owner, Feature original) {
        var matches = owner.getFeature().stream().filter(f -> f == original || f.redefines(original)).toList();
        if (matches.size() != 1) throw new IllegalArgumentException("Missing/ambiguous contextual member " + original.getQualifiedName());
        return matches.getFirst();
    }

    static List<Element> values(Feature feature, Set<Feature> visiting) {
        if (!visiting.add(feature)) throw new IllegalArgumentException("Cyclic native feature values");
        var expression = FeatureUtil.getValueExpressionFor(feature);
        if (expression == null) return null;
        var evaluated = ExpressionEvaluator.INSTANCE.evaluate(expression, null);
        if (evaluated == null) throw new IllegalArgumentException("Native value unavailable: " + feature.getQualifiedName());
        var result = new ArrayList<Element>();
        for (var item : evaluated) {
            if (item instanceof LiteralInteger || item instanceof LiteralBoolean || item instanceof LiteralRational)
                result.add(item);
            else if (item instanceof Feature ref && FeatureUtil.getValueExpressionFor(ref) != null) {
                var nested = values(ref, new HashSet<>(visiting));
                if (nested == null) throw new IllegalArgumentException("Unselected referenced value");
                result.addAll(nested);
            } else result.add(item);
        }
        return result;
    }

    static Map<String,Object> scalar(Feature feature) {
        var result = new LinkedHashMap<String,Object>();
        result.put("feature", symbol(feature));
        var evaluated = values(feature, new HashSet<>());
        result.put("selected", evaluated != null);
        if (evaluated == null) return result;
        var items = new ArrayList<Object>();
        for (var value : evaluated) {
            if (value instanceof LiteralInteger number) items.add(number.getValue());
            else if (value instanceof LiteralBoolean bool) items.add(bool.isValue());
            else throw new IllegalArgumentException("Nonliteral selected parameter: " + feature.getQualifiedName());
        }
        result.put("values", items);
        return result;
    }

    static Map<String,Object> allocation(AllocationUsage allocation, Type context) {
        var result = new LinkedHashMap<String,Object>();
        result.put("id", allocation.getDeclaredShortName());
        var source = allocation.getSourceFeature();
        if (source == null || allocation.getTargetFeature().size() != 1)
            throw new IllegalArgumentException("Unresolved/nonbinary allocation");
        if (context != null && source.getChainingFeature().isEmpty()) source = contextual(context, source);
        result.put("source", chain(source));
        result.put("target", chain(allocation.getTargetFeature().getFirst()));
        return result;
    }

    static Map<String,Object> collection(Type owner, String name, JsonObject query) {
        var collection = feature(owner, name);
        var expression = FeatureUtil.getValueExpressionFor(collection);
        if (expression == null) throw new IllegalArgumentException("Selected collection has no explicit membership: " + name);
        var values = ExpressionEvaluator.INSTANCE.evaluate(expression, null);
        if (values == null || values.isEmpty()) throw new IllegalArgumentException("Selected collection unavailable: " + name);
        var members = new ArrayList<Map<String,Object>>();
        for (var value : values) {
            if (!(value instanceof Feature member)) throw new IllegalArgumentException("Nonfeature collection member");
            members.add(symbol(contextual(owner, member)));
        }
        var result = new LinkedHashMap<String,Object>();
        result.put("feature", symbol(collection));
        result.put("ordered", FeatureUtil.checkIsOrdered(collection, new HashSet<>()));
        result.put("members", members);
        result.put("multiplicityUpperBoundReferences", upperBoundReferences(collection));
        if (query.has("memberReferences")) {
            var references = new LinkedHashMap<String,Object>();
            for (var value : values) {
                var member = contextual(owner, (Feature)value);
                var fields = new LinkedHashMap<String,Object>();
                for (var field : query.getAsJsonArray("memberReferences")) {
                    var target = feature(member, field.getAsString());
                    var expression2 = FeatureUtil.getValueExpressionFor(target);
                    if (expression2 == null) throw new IllegalArgumentException("Unbound member reference");
                    var related = ExpressionEvaluator.INSTANCE.evaluate(expression2, null);
                    fields.put(field.getAsString(), related.stream().map(item -> symbol((Feature)item)).toList());
                }
                references.put(member.getQualifiedName(), fields);
            }
            result.put("memberReferences", references);
        }
        result.put("inheritedAllocations", owner.getFeature().stream().filter(f -> f instanceof AllocationUsage)
            .map(f -> allocation((AllocationUsage)f, owner)).toList());
        return result;
    }

    static List<String> upperBoundReferences(Feature feature) {
        var result = new TreeSet<String>();
        for (var multiplicity : feature.multiplicities()) {
            if (!(multiplicity instanceof MultiplicityRange range) || range.getUpperBound() == null) continue;
            var upper = range.getUpperBound();
            var elements = new ArrayList<org.eclipse.emf.ecore.EObject>();
            elements.add(upper);
            upper.eAllContents().forEachRemaining(elements::add);
            for (var element : elements) {
                Feature target = element instanceof FeatureReferenceExpression ref ? ref.getReferent()
                    : element instanceof FeatureChainExpression chain ? chain.getTargetFeature() : null;
                if (target != null && target.getQualifiedName() != null) result.add(target.getQualifiedName());
            }
        }
        return new ArrayList<>(result);
    }

    public static void main(String[] args) throws Exception {
        var output = System.out;
        System.setOut(System.err);
        var request = JsonParser.parseReader(new InputStreamReader(System.in, StandardCharsets.UTF_8)).getAsJsonObject();
        var engine = SysMLInteractive.getInstance();
        engine.setVerbose(false);
        engine.loadLibrary(args[0]);
        var resources = new LinkedHashMap<String,Resource>();
        for (var entry : request.getAsJsonObject("files").entrySet()) {
            var resource = engine.createResource(Path.of("snapshot", entry.getKey()).toAbsolutePath().toString());
            resource.load(new ByteArrayInputStream(entry.getValue().getAsString().getBytes(StandardCharsets.UTF_8)), Map.of("ENCODING", "UTF-8"));
            engine.addInputResource(resource);
            engine.addResourceToIndex(resource);
            if (!resource.getErrors().isEmpty()) throw new IllegalArgumentException("Native source parse failed: " + entry.getKey());
            resources.put(entry.getKey(), resource);
        }
        var result = new LinkedHashMap<String,Object>();
        var parameters = new LinkedHashMap<String,Object>();
        for (var query : request.getAsJsonObject("values").entrySet()) {
            var selected = engine.resolve(query.getValue().getAsString());
            if (!(selected instanceof Feature feature)) throw new IllegalArgumentException("Unresolved selected value " + query.getKey());
            parameters.put(query.getKey(), scalar(feature));
        }
        result.put("parameters", parameters);
        var collections = new LinkedHashMap<String,Object>();
        for (var query : request.getAsJsonObject("collections").entrySet()) {
            var item = query.getValue().getAsJsonObject();
            var selected = engine.resolve(item.get("owner").getAsString());
            if (!(selected instanceof Type owner)) throw new IllegalArgumentException("Unresolved collection owner");
            var projected = collection(owner, item.get("feature").getAsString(), item);
            projected.put("ownerChain", ownerChain(engine, item.get("owner").getAsString()));
            collections.put(query.getKey(), projected);
        }
        result.put("collections", collections);
        var multiplicities = new LinkedHashMap<String,Object>();
        if (request.has("multiplicities")) for (var query : request.getAsJsonObject("multiplicities").entrySet()) {
            var item = query.getValue().getAsJsonObject();
            var owner = (Type)engine.resolve(item.get("owner").getAsString());
            var selected = feature(owner, item.get("feature").getAsString());
            multiplicities.put(query.getKey(), Map.of("feature", symbol(selected),
                "upperBoundReferences", upperBoundReferences(selected)));
        }
        result.put("multiplicities", multiplicities);
        var allocations = new ArrayList<Map<String,Object>>();
        var bindings = new ArrayList<Map<String,Object>>();
        var owners = new HashSet<String>();
        if (request.has("partOwners"))
            request.getAsJsonArray("partOwners").forEach(id -> owners.add(id.getAsString()));
        var parts = new LinkedHashMap<String,Object>();
        for (var resource : resources.values()) resource.getAllContents().forEachRemaining(object -> {
            // ConnectionUsage is also a PartUsage in the metamodel. Select ordinary parts only.
            if (!owners.isEmpty() && object instanceof PartUsage part
                && !(part instanceof ConnectionUsage) && part.getOwningType() != null) {
                var owner = part.getOwningType().getDeclaredShortName();
                var id = part.getDeclaredShortName();
                if (owners.contains(owner) && id != null) {
                    var fact = Map.of("owner", owner, "composite", part.isComposite() && !part.isReference());
                    if (parts.putIfAbsent(id, fact) != null)
                        throw new IllegalArgumentException("Ambiguous native part ID: " + id);
                }
            }
            if (object instanceof AllocationUsage allocation && allocation.getDeclaredShortName() != null)
                allocations.add(allocation(allocation, null));
            if (object instanceof BindingConnector binding && binding.getSourceFeature() != null
                && binding.getTargetFeature().size() == 1) {
                bindings.add(Map.of("source", chain(binding.getSourceFeature()),
                                    "target", chain(binding.getTargetFeature().getFirst())));
            }
        });
        if (!owners.isEmpty()) result.put("ownedParts", parts);
        result.put("allocations", allocations);
        result.put("bindings", bindings);
        var active = new ArrayList<String>();
        var terms = new ArrayList<String>();
        for (var entry : request.getAsJsonObject("nativeObligations").entrySet()) {
            var specification = entry.getValue().getAsJsonObject();
            boolean selected = true;
            for (var field : specification.getAsJsonArray("requires")) {
                var parameter = (Map<?,?>)parameters.get(field.getAsString());
                selected &= Boolean.TRUE.equals(parameter.get("selected"));
            }
            if (!selected) continue;
            active.add(entry.getKey());
            terms.add("(if (" + specification.get("expression").getAsString() + ") ? "
                + (1 << (active.size() - 1)) + " else 0)");
        }
        var generated = "package SelectedConfigurationAssessment { calc def Assess { return : ScalarValues::Integer = "
            + String.join(" + ", terms) + "; } }";
        var name = "SelectedConfigurationAssessment.sysml";
        var wrapper = engine.createResource(Path.of("snapshot",name).toAbsolutePath().toString());
        wrapper.load(new ByteArrayInputStream(generated.getBytes(StandardCharsets.UTF_8)), Map.of("ENCODING", "UTF-8"));
        if (!wrapper.getErrors().isEmpty()) throw new IllegalArgumentException("Generated native invocation parse failed");
        engine.addInputResource(wrapper);
        engine.addResourceToIndex(wrapper);
        resources.put(name, wrapper);
        var calculation = new JsonObject();
        calculation.addProperty("file", name);
        calculation.addProperty("name", "SelectedConfigurationAssessment::Assess");
        calculation.add("arguments", new JsonArray());
        var evaluation = new JsonObject();
        // Delegate unchanged to the exact hash-verified published adapter and official evaluator.
        SkyViewValidator.evaluateCalculation(engine, resources, calculation, evaluation);
        result.put("activeObligations", active);
        result.put("generatedInvocation", generated);
        result.put("nativeResult", evaluation);
        result.put("nativeParsing", "passed; full static validation is a separate preceding gate");
        output.println(new Gson().toJson(result));
    }
}
