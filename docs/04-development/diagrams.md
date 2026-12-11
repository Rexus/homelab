# Diagram conventions

Use the [SysML v2 model](../../architecture/README.md) for the architecture and SkyView for its saved
views. Each figure answers a specific question. Embed the published SVG where readers ask that
question, and link it to the full-size SVG. The caption explains the view, links the exact `.sysml`
file and names the saved view shown in SkyView. The [publication contract](../engineering/publication.md)
lists the registered views, source of record and verification commands.

## Layout

- Place Tier 2 above Tier 1 above Tier 0, with physical hardware below. Tier bands show ownership.
- Read DMZ, Services and Control from left to right. Networks and trust boundaries remain separate
  from tier ownership, execution placement and permission.
- Put consumers on the left and providers on the right where the relationship stays readable.
  Place administrators below clients, bootstrap near hardware and offline custody outside connected
  runtimes. If host or tier grouping makes an exception clearer, preserve the relationship direction.
- Group replicas inside their actual owner. Use a focused saved view when overall context or repeated
  detail obscures purpose. Frames can clarify scope without adding composition or authority.

## Sequence interactions

Use the native behavior to trace participants, succession, payloads and authorization conditions.
Keep exact commands, decision branches, retries and later operator checks in the owning procedure.
If the renderer cannot display the required behavior faithfully, use numbered interactions in the
procedure. Preserve message order, direction, guarded alternatives and failure outcomes.

## Compact block composition

Use a structural view for containment and allocation. Keep deployment order, resource sizing,
option comparisons and measured data in their owning checklists or tables. Link editable reference
illustrations if exact product or site-input detail helps beyond the scope of the published view.

## Abstraction and implementation

- A logical view describes responsibilities, interfaces and governing contracts. A solution view names
  selected products and placement when the source establishes them. A deployment example describes
  the actual IaC inputs and prerequisites for the selected path.
- Differentiate software workloads, VM or Kubernetes execution and physical resources. Link a
  deployment figure to its configuration or implementation where the reader must act.
- Describe design intent, reference selections and commissioned evidence separately. A published
  view cannot prove a deployment, recovery result or accepted site configuration.

## Boundaries and colour

Use the default SkyView presentation. Label scopes, roles and relationships explicitly so their
meaning survives theme changes. Review tier order, direction, container ownership, label fit and
readability at both regular and narrow guide widths. Retained editable SVGs use the
[reference palette](../08-reference/diagrams/palette.json) where applicable.

## Verification

1. Run `python3 scripts/skyview/check_guide_figures.py`. It checks every inline SVG and its caption
   against the manifest and saved selection. It also checks that readers can reach all published views
   from the guides and that the guide bodies contain no Mermaid fences.
2. Run the pinned native validation and `publish --check` from the
   [publication guide](../engineering/publication.md#publish-and-check). This regenerates every
   registered view and compares the SVGs and manifest byte for byte.
3. Review the rendered guide. Follow the caption link to the source file and open its named view in
   SkyView. Confirm the figure answers the section's question and the surrounding text states the
   limits of the selected scope.

### Export a review copy

Export or open the full-size published SVG from its inline figure. Reconcile any saved-layout
changes with the owning model and sidecar, then run the checks above. This review path uses
versioned input and output files, so the reader does not need a connection to a running SkyView
instance to open the published SVG.

## References

- [Project-tree guide](skyview.md)
- [Native conventions](../engineering/conventions.md)
- [View ownership and publication](../engineering/publication.md)
