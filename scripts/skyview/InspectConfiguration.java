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

    static boolean exactlyOne(Feature role) {
        return role.getMultiplicity() instanceof MultiplicityRange range && range.hasBounds(1, 1);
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
            if (item instanceof LiteralInteger || item instanceof LiteralBoolean || item instanceof LiteralRational
                || item instanceof LiteralString)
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
            else if (value instanceof LiteralString text) items.add(text.getValue());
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

    // Compare the actual selected occurrences against the definition by native object identity.
    // A usage-local shadow or a copied structure with the same labels must not pass.
    static Map<String,Object> sharedFeatures(Feature member, Type definition) {
        if (!member.getType().contains(definition))
            throw new IllegalArgumentException("Expected shared definition on " + member.getQualifiedName());
        var shared = new TreeMap<String,Object>();
        for (var field : definition.getFeature()) {
            if (field.getOwningType() != definition || field.effectiveName() == null) continue;
            if (feature(member, field.effectiveName()) != field)
                throw new IllegalArgumentException("Shadowed shared feature: " + field.getQualifiedName());
            shared.put(field.effectiveName(), symbol(field));
        }
        if (member.getFeature().stream().anyMatch(f -> f.getOwningType() == member && !(f instanceof Multiplicity)))
            throw new IllegalArgumentException("Unexpected local feature on " + member.getQualifiedName());
        return shared;
    }

    // Both guest profiles inherit one full-copy selection. Resolve the contextual source,
    // including the reference through the bootstrap realization, to its actual declaration.
    static Map<String,Object> checkClone(Type guest, ItemUsage template, AttributeUsage mode,
                                         Feature sourceRole, Feature diskRole) {
        if (feature(guest, mode.effectiveName()) != mode)
            throw new IllegalArgumentException("Expected inherited platform clone mode on " + guest.getQualifiedName());
        var source = contextual(guest, sourceRole);
        var selected = values(source, new HashSet<>());
        if (!(source instanceof ItemUsage reference) || !reference.isReference()
            || selected == null || selected.size() != 1
            || !(selected.getFirst() instanceof Feature target)
            || (target != template && (target.getChainingFeature().isEmpty()
                || target.getChainingFeature().getLast() != template)))
            throw new IllegalArgumentException("Incorrect clone source on " + guest.getQualifiedName());
        var disk = contextual(template, diskRole);
        if (!(disk instanceof PartUsage part) || !part.isComposite() || part.isReference())
            throw new IllegalArgumentException("Expected owned template disk on " + template.getQualifiedName());
        return new TreeMap<>(Map.of("cloneMode", symbol(mode), "target", symbol(template), "sourceDisk", symbol(disk)));
    }

    // Compare the bound source occurrence and the inherited service declaration separately.
    // The two operating systems have their own running agents, not a shared service instance.
    static void sharedGuestProfile(SysMLInteractive engine, JsonObject query, Map<String,Object> result) {
        var templateType = (ItemDefinition)engine.resolve(query.get("templateType").getAsString());
        var template = (ItemUsage)engine.resolve(query.get("template").getAsString());
        var cloneMode = (AttributeUsage)engine.resolve(query.get("cloneMode").getAsString());
        var sourceRole = (ItemUsage)engine.resolve(query.get("sourceRole").getAsString());
        var diskRole = (PartUsage)engine.resolve(query.get("diskRole").getAsString());
        var manualGuest = (PartUsage)engine.resolve(query.get("manualGuest").getAsString());
        var manualSource = (ItemUsage)engine.resolve(query.get("manualSource").getAsString());
        var manual = checkClone(manualGuest, manualSource, cloneMode, sourceRole, diskRole);
        manual.put("guest", symbol(manualGuest));
        result.put("manualClone", manual);
        // A service may need a different OS qualification. Bind its own template
        // while requiring the same inherited full-copy mode and owned source disk.
        var examples = new TreeMap<String,Object>();
        for (var entry : query.getAsJsonObject("examples").entrySet()) {
            var guest = (PartUsage)engine.resolve(entry.getKey());
            var source = (ItemUsage)engine.resolve(entry.getValue().getAsString());
            var selected = checkClone(guest, source, cloneMode, sourceRole, diskRole);
            if (guest.getDeclaredShortName() == null || examples.put(guest.getDeclaredShortName(), selected) != null)
                throw new IllegalArgumentException("Expected a distinct named clone example: " + entry.getKey());
        }
        result.put("serviceClones", examples);
        var osType = (PartDefinition)engine.resolve(query.get("osType").getAsString());
        var service = feature(osType, query.get("service").getAsString());
        if (!(service instanceof PartUsage agent) || agent.getOwningType() != osType
            || !agent.isComposite() || agent.isReference()
            || !(agent.getMultiplicity() instanceof MultiplicityRange range) || !range.hasBounds(1, 1))
            throw new IllegalArgumentException("Expected one owned service in the selected guest OS profile");
        sharedFeatures(template, templateType);
        var consumers = new TreeMap<String,Object>();
        for (var entry : query.getAsJsonObject("consumers").entrySet()) {
            var selection = entry.getValue().getAsJsonObject();
            var source = (ItemUsage)engine.resolve(selection.get("source").getAsString());
            var os = (PartUsage)engine.resolve(selection.get("os").getAsString());
            var expression = FeatureUtil.getValueExpressionFor(source);
            var targets = expression == null ? null : ExpressionEvaluator.INSTANCE.evaluate(expression, null);
            if (!source.isReference() || targets == null || targets.size() != 1 || targets.getFirst() != template)
                throw new IllegalArgumentException("Expected shared platform template reference on " + entry.getKey());
            sharedFeatures(source, templateType);
            if (!os.getType().contains(osType) || feature(os, agent.effectiveName()) != agent)
                throw new IllegalArgumentException("Expected inherited platform guest agent on " + entry.getKey());
            var profile = checkClone(os.getOwningType(), template, cloneMode, sourceRole, diskRole);
            // These nested fields are serialized directly into the reproducible publication manifest.
            profile.put("source", symbol(source));
            profile.put("os", symbol(os));
            profile.put("agent", symbol(agent));
            consumers.put(entry.getKey(), profile);
        }
        result.put("guestProfile", consumers);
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

    // Project the actual provider path and named VM references. Parameterized populations
    // expose their binding connectors separately, without constructing artificial VM slots.
    static Map<String,Object> groupReference(PartUsage part, Type vmType) {
        var result = new LinkedHashMap<String,Object>();
        result.put("owner", part.getOwningType().getQualifiedName());
        result.put("composite", part.isComposite() && !part.isReference());
        var providers = new ArrayList<List<Map<String,Object>>>();
        for (var subset : part.getOwnedSubsetting())
            if (!subset.isImplied()) providers.add(chain(subset.getSubsettedFeature()));
        result.put("providers", providers);
        var members = feature(part, "resources");
        if (FeatureUtil.getValueExpressionFor(members) != null) {
            var selected = ExpressionEvaluator.INSTANCE.evaluate(FeatureUtil.getValueExpressionFor(members), null);
            if (selected == null) throw new IllegalArgumentException("Unresolved VM group " + part.getQualifiedName());
            result.put("members", selected.stream().map(value -> symbol((Feature)value)).toList());
            result.put("count", scalar(feature(part, "resourceCount")).get("values"));
            // Compare against the actual owned VMs, with no second inventory in the checker.
            result.put("guests", part.getOwningType().getFeature().stream()
                .filter(f -> f.getOwningType() == part.getOwningType() && f instanceof PartUsage
                    && f.isComposite() && f.getType().stream().anyMatch(t -> t.specializes(vmType)))
                .map(Feature::getDeclaredShortName).sorted().toList());
        }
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
            if (item.has("countRefinement")) {
                var count = item.getAsJsonObject("countRefinement");
                var base = engine.resolve(count.get("base").getAsString());
                var refined = engine.resolve(count.get("refined").getAsString());
                if (!(base instanceof Feature original) || !(refined instanceof Feature local)
                        || !local.redefines(original)
                        || contextual(owner, local) != feature(owner, original.effectiveName()))
                    throw new IllegalArgumentException("Unresolved collection count redefinition");
                projected.put("countRefinement", List.of(local.getQualifiedName(), original.getQualifiedName()));
            }
            if (item.has("sharedDefinition")) {
                var definition = (Type)engine.resolve(item.get("sharedDefinition").getAsString());
                var fields = new TreeMap<String,Object>();
                for (var value : values(feature(owner, item.get("feature").getAsString()), new HashSet<>())) {
                    var member = contextual(owner, (Feature)value);
                    fields.put(member.getDeclaredShortName(), sharedFeatures(member, definition));
                }
                projected.put("sharedFeatures", fields);
            }
            projected.put("ownerChain", ownerChain(engine, item.get("owner").getAsString()));
            collections.put(query.getKey(), projected);
        }
        result.put("collections", collections);
        if (request.has("guestProfile"))
            sharedGuestProfile(engine, request.getAsJsonObject("guestProfile"), result);
        var multiplicities = new LinkedHashMap<String,Object>();
        if (request.has("multiplicities")) for (var query : request.getAsJsonObject("multiplicities").entrySet()) {
            var item = query.getValue().getAsJsonObject();
            var owner = (Type)engine.resolve(item.get("owner").getAsString());
            var selected = feature(owner, item.get("feature").getAsString());
            // These records enter the publication manifest. Map.of iteration order varies across JVMs.
            multiplicities.put(query.getKey(), new TreeMap<>(Map.of("feature", symbol(selected),
                "upperBoundReferences", upperBoundReferences(selected))));
        }
        result.put("multiplicities", multiplicities);
        var allocations = new ArrayList<Map<String,Object>>();
        var bindings = new ArrayList<Map<String,Object>>();
        var hostVlans = new TreeMap<String,Object>();
        var networkRole = request.has("hostVlanNetwork") ? engine.resolve(request.get("hostVlanNetwork").getAsString()) : null;
        var owners = new HashSet<String>();
        if (request.has("partOwners"))
            request.getAsJsonArray("partOwners").forEach(id -> owners.add(id.getAsString()));
        var parts = new LinkedHashMap<String,Object>();
        var operations = new TreeMap<String,Object>();
        if (request.has("operationScopes")) {
            for (var selector : request.getAsJsonArray("operationScopes")) {
                var scope = (PartUsage)engine.resolve(selector.getAsString());
                var selected = values(feature(scope, "operations"), new HashSet<>());
                if (selected == null || selected.isEmpty())
                    throw new IllegalArgumentException("Unselected audit operations");
                for (var entry : selected) {
                    if (!(entry instanceof ItemUsage op) || op.getOwningType() != scope ||
                        !op.isComposite() || op.isReference() || op.getDeclaredShortName() == null)
                        throw new IllegalArgumentException("Operation outside the selected owner: " + scope.getQualifiedName());
                    var fields = new TreeMap<String,Object>();
                    fields.put("owner", scope.getDeclaredShortName());
                    for (String key : List.of("producer", "kind", "decision", "ingressPaths")) {
                        var items = (List<?>)scalar(feature(op, key)).get("values");
                        if (items == null || items.isEmpty() || items.stream().anyMatch(x -> !(x instanceof String s) || s.isBlank())
                            || new HashSet<>(items).size() != items.size() || (!key.equals("ingressPaths") && items.size() != 1))
                            throw new IllegalArgumentException("Invalid " + key + " on " + op.getQualifiedName());
                        fields.put(key, key.equals("ingressPaths") ? items : items.getFirst());
                    }
                    var withdrawal = (List<?>)scalar(feature(op, "withdrawal")).get("values");
                    if (withdrawal == null || withdrawal.size() != 1 || !(withdrawal.getFirst() instanceof Boolean))
                        throw new IllegalArgumentException("Unselected access effect for " + op.getQualifiedName());
                    fields.put("withdrawal", withdrawal.getFirst());
                    var blocked = (List<?>)scalar(feature(op, "requiredBlockedPaths")).get("values");
                    var routes = (List<?>)fields.get("ingressPaths");
                    if (blocked != null && (!routes.containsAll(blocked) || blocked.size() >= routes.size()
                            || new HashSet<>(blocked).size() != blocked.size()))
                        throw new IllegalArgumentException("Invalid disabled ingress on " + op.getQualifiedName());
                    fields.put("requiredBlockedPaths", blocked == null ? List.of() : blocked);
                    if (operations.putIfAbsent(op.getDeclaredShortName(), fields) != null)
                        throw new IllegalArgumentException("Duplicate audit operation " + op.getDeclaredShortName());
                }
            }
            result.put("sensitiveOperations", operations);
        }
        var groups = new TreeMap<String,Object>();
        var ruleType = request.has("groupType") ? (Type)engine.resolve(request.get("groupType").getAsString()) : null;
        var vmType = ruleType == null ? null : (Type)engine.resolve(request.get("vmType").getAsString());
        for (var resource : resources.values()) resource.getAllContents().forEachRemaining(object -> {
            if (request.has("operationScopes") && object instanceof PartUsage group
                    && "HL-RC-AUTHORITY".equals(group.getDeclaredShortName())) {
                var authority = new TreeMap<String,Object>();
                for (String key : List.of("voterCount", "quorum")) {
                    var numbers = (List<?>)scalar(feature(group, key)).get("values");
                    if (numbers == null || numbers.size() != 1 || !(numbers.getFirst() instanceof Number))
                        throw new IllegalArgumentException("Unresolved receipt group " + key);
                    authority.put(key, numbers.getFirst());
                }
                var members = values(feature(group, "members"), new HashSet<>());
                var names = new ArrayList<String>();
                if (members == null) throw new IllegalArgumentException("Missing receipt group membership");
                for (var entry : members) {
                    if (!(entry instanceof PartUsage node) || node.getOwningType() != group ||
                        node.getDeclaredName() == null || names.contains(node.getDeclaredName()) ||
                        !node.isComposite() || node.isReference())
                        throw new IllegalArgumentException("Invalid receipt member");
                    names.add(node.getDeclaredName());
                }
                authority.put("voters", names);
                if (result.putIfAbsent("receiptAuthority", authority) != null)
                    throw new IllegalArgumentException("Ambiguous receipt authority");
            }
            if (ruleType != null && object instanceof PartUsage group && group.getDeclaredShortName() != null
                && group.getType().contains(ruleType)) {
                if (groups.putIfAbsent(group.getDeclaredShortName(), groupReference(group, vmType)) != null)
                    throw new IllegalArgumentException("Ambiguous VM group " + group.getDeclaredShortName());
            }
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
                // Follow both ends of each host VLAN, from the bridge's selected bond
                // through the local network reference to the shared Fabric segment.
                var source = binding.getSourceFeature().getChainingFeature();
                if (networkRole != null && source.size() == 2 && source.getLast() == networkRole) {
                    var vlan = source.getFirst();
                    var target = binding.getTargetFeature().getFirst();
                    var selected = values(target, new HashSet<>());
                    if (!(target instanceof PartUsage networkRef) || !networkRef.isReference()
                        || selected == null || selected.size() != 1 || !(selected.getFirst() instanceof Feature segment))
                        throw new IllegalArgumentException("Expected one network for " + vlan.getQualifiedName());
                    var links = segment.getChainingFeature();
                    var network = links.isEmpty() ? segment : links.getLast();
                    if (!(vlan.getOwningType() instanceof PartUsage bridge))
                        throw new IllegalArgumentException("Expected a bridge owning " + vlan.getQualifiedName());
                    var port = feature(bridge, "bridgePort");
                    var upstream = values(port, new HashSet<>());
                    if (!(port instanceof PartUsage ref) || !ref.isReference() || upstream == null || upstream.size() != 1
                        || !(upstream.getFirst() instanceof PartUsage bond) || bond.getOwningType() != bridge.getOwningType())
                        throw new IllegalArgumentException("Expected a bond on this host for " + vlan.getQualifiedName());
                    var row = new TreeMap<String,Object>();
                    row.put("bond", bond.getDeclaredShortName());
                    row.put("explicitUnitMultiplicity", exactlyOne(vlan) && exactlyOne(target) && exactlyOne(network));
                    row.put("bridge", vlan.getOwningType().getDeclaredName());
                    row.put("name", vlan.getDeclaredName());
                    row.put("network", network.getDeclaredShortName());
                    row.put("tag", scalar(feature(network, "referenceVlan")).get("values"));
                    if (hostVlans.putIfAbsent(vlan.getDeclaredShortName(), row) != null)
                        throw new IllegalArgumentException("Multiple networks bound to " + vlan.getQualifiedName());
                }
            }
        });
        if (networkRole != null) result.put("hostVlans", hostVlans);
        if (!owners.isEmpty()) result.put("ownedParts", parts);
        if (ruleType != null) result.put("protectedGroups", groups);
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
