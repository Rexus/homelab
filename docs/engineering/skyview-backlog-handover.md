# SkyView modeling and native evaluation findings

The original placement findings 1–6 were verified against SkyView **v0.10.1**, clean revision
`824d4ba6e0c64e299f6165d974920c3d0d355e5b` (Linux executable SHA256
`6f2a2de0bd7e7046f277ae66fadaa3488481fae9ad421b884bca3d3214bcd2f8`).
The original offline comparison used the v0.9.0/`4e362c6` publication pin.
Later checks identify the versions they tested. The Homelab work includes no
SkyView application changes.

Configuration findings 7–10 distinguish the partial SkyView projection parser from
the official 2026-04 Pilot evaluator used by the pinned adapter. Before that work,
the app had changed externally to a modified build of the same revision, executable
`ce964d95461384fbdfdb14fcaa5d2e2091d7654059ae01a6c9037a053c52bacb`.
Its project export still matched the accepted baseline. This task did not update the app.

The affected Homelab source passes its complete native SysML gate. These are
projection/presentation limits, not permission to weaken native types, duplicate
instances, replace allocations with dependencies, or flatten contextual paths.

## Contents

- [Figure adoption handover](#figure-adoption-handover)
- [Contextual inherited members](#1-saved-views-cannot-select-contextual-inherited-members)
- [Beta.2 development check for guest and template endpoints](#beta2-development-check-for-inherited-template-and-guest-parts)
- [Sibling-file declarations](#2-saved-views-cannot-select-sibling-file-declarations)
- [Allocation endpoints and edges](#3-native-allocation-syntax-loses-endpoints-and-cannot-render-allocation-edges)
- [Ineffective presentation fields](#4-accepted-presentation-fields-are-silently-ineffective)
- [Offline complete-project input](#5-offline-rendering-has-no-complete-project-input)
- [Intersecting swimlane guides](#6-enhancement-independent-intersecting-swimlane-guides)
- [Native standard sum execution](#7-native-standard-sum-can-produce-no-value)
- [Native replica distinctness execution](#8-native-replica-distinctness-can-return-an-unsafe-true)
- [Sequence arguments and CLI evaluation](#9-enhancement-native-sequence-arguments-and-cli-evaluation)
- [Configuration syntax projection](#10-valid-configuration-syntax-produces-projection-warnings)
- [Quoted binding projection](#11-quoted-outer-bindings-create-false-elements-and-break-edges)
- [Documentation ownership projection](#12-documentation-can-leak-to-the-next-sibling)
- [Structural-binding evaluation qualification](#13-qualify-calculations-that-depend-on-structural-bindings)
- [Concerns, framing and library namespaces](#14-concerns-framing-and-library-namespaces-are-not-faithfully-projected)
- [Explicit flow payload types](#15-explicit-flow-payload-types-are-not-projected)
- [Existing working controls](#what-already-works)

<a id="1-saved-views-cannot-select-contextual-inherited-members"></a>

## 1. Inherited members render but their internal connectors lose the usage context

**Current scope.** The original v0.10.1 finding was that three KaaS usages of one
`KubernetesService` exposed only the three shared `memberA/B/C` declarations. Selecting
the same declaration three times gave a duplicate selection. The original path
`HomelabLogicalArchitecture::context::homelab::'Lab KaaS'::memberA` was unresolved.
The KaaS placement view uses typed, bound references to the existing occurrences.

The pinned v0.14.0 CLI supports **distinct inherited member cards**. Select the usage,
then use **Browse members** in the [workbench](https://github.com/Rexus/SkyView/blob/v0.14.0/docs/help/README.md)
or use the occurrence key below. A declaration ID still selects the declaration itself.
For example, the 2026-12-13 `private-cloud-boundary` check rejected placing the declaration
`HL-APPLICATIONS` under `HL-SYSTEM`. The [published selection](../../scripts/skyview/Homelab.views.json)
uses its declaring `HL-SYSTEM-TYPE` for the six roles. That ownership check says nothing
about an occurrence key.

### Cache connections and member count

On 2026-12-15 the same one-file example gave the results below with both official
Linux amd64 CLIs. The publication pin remains v0.14.0.

| CLI | Clean revision | Executable SHA-256 |
| --- | --- | --- |
| v0.14.0 | `33bbad69c8b4f99f173f9a9e8347a8b8a91f805a` | `15370849cdc8b02e5424338fe52bd0b2523069e91486d8610b3c75e26dc7dbd6` |
| v0.16.0 | `0c3e57444834a23d37de0f2bb7ec8b5c4ee3256d` | `8d523b3bd882ff4810f3de8ed3c52f5bc4745b0d13bd6f8bb272d22ff4627a3c` |

**Reproduce** in an empty Linux scratch directory with Python 3 and the
[publication environment](publication.md#publish-and-check). The script keeps one
selection file per case and prints each render's exit code.

```bash
cat > IntakeProbe.sysml <<'SYSML'
package IntakeProbe {
    port def CachePort;
    part def CacheOS { port mount : CachePort; }
    part def Volume { port access : CachePort; }
    part def <'GUEST'> Guest {
        part <'HL-CACHE-OS'> 'Linux guest OS' : CacheOS;
        part <'DISK'> disk : Volume;
        connection <'IO'> cacheIo connect 'Linux guest OS'.mount to disk.access;
    }
    part <'A'> 'cache-1' : Guest;
    part <'B'> 'cache-2' : Guest;
}
SYSML
"$SKYVIEW_BIN" lint -project-dir . -toolchain "$SKYVIEW_SYSML_HOME" -report lint.json
python3 - <<'PY'
import json, os, subprocess
from pathlib import Path

def card(key, x, y, width, height, parent=None):
    node = dict(element=key, x=x, y=y, width=width, height=height)
    if parent:
        node['parent'] = parent
    return node

def render(name, members, edge=None):
    nodes = []
    for row, (vm, system, disk) in enumerate(members):
        y = 40 + row * 260
        nodes += [card(vm, 20, y, 770, 230), card(system, 55, y+70, 260, 120, vm),
                  card(disk, 510, y+70, 240, 120, vm)]
    edges = [] if edge is None else [{
        'element': edge, 'from': members[0][1], 'to': members[0][2],
        'points': [[315,170],[510,170]], 'label': [412,150]}]
    view = dict(id='test', title='Guest', owner='.', subject='IntakeProbe',
                presentation=True, width=820, height=570, nodes=nodes, edges=edges)
    Path(name+'.json').write_text(json.dumps(dict(version=2, views=[view])))
    result = subprocess.run([os.environ['SKYVIEW_BIN'], 'render', '-in', 'IntakeProbe.sysml',
                             '-views', name+'.json', '-view', 'test', '-out', name+'.svg'])
    print(name, result.returncode)

pair = [(vm, f'occurrence:{vm}#Linux%20guest%20OS', f'occurrence:{vm}#disk') for vm in 'AB']
render('pair', pair)
render('definition', [('GUEST', 'HL-CACHE-OS', 'DISK')], 'IO')
render('inherited', pair, 'occurrence:A#cacheIo')
render('member-id', [('A', 'occurrence:A#HL-CACHE-OS', 'occurrence:A#disk')])
render('literal', [('A', 'occurrence:A#Linux guest OS', 'occurrence:A#disk')])
render('quotes', [('A', "occurrence:A#'Linux guest OS'", 'occurrence:A#disk')])
PY
```

The pinned 2026-04 native check passed for this file with zero diagnostics.
Both release CLIs returned the following render results.

| Selection | Observed outcome |
| --- | --- |
| `pair` | 0. Both VMs contain their own inherited OS and disk. |
| `definition` | 0. The defining guest shows the OS-to-disk connection. |
| `inherited` | 1. `edge occurrence:A#cacheIo endpoints differ from native model`. |
| `member-id` | 1. `member "HL-CACHE-OS" not found in IntakeProbe::cache-1`. |
| `literal` and `quotes` | Literal spaces work. Adding the SysML name's single quotes causes a member lookup failure. |

The [selector](https://github.com/Rexus/SkyView/blob/v0.14.0/internal/sysml/view_identity.go)
accepts a unique short ID for the **anchor** before `#`. Each subsequent segment is a
member **name**, URL-escaped and separated by `/`. For a nested service the same test
with a `Squid` part in `CacheOS` uses `occurrence:A#Linux%20guest%20OS/Squid`.
Keep the OS occurrence as the parent. Use the actual declared names after any rename.

**Expected correction.** Resolve both endpoints of `occurrence:A#cacheIo` under A,
retain their declaration links and draw the edge between A's two cards. Repeat for B.
Reject an edge from A's OS to B's disk. The
[presentation check](https://github.com/Rexus/SkyView/blob/v0.14.0/internal/views/presentation.go)
should continue to require exact endpoint identity.

**Homelab scope.** In an isolated [guest model](../../architecture/model/software-intake/solution/SoftwareIntakeProductArchitecture.sysml)
copy with two plain typed VM usages, the [pair view](../../scripts/skyview/SoftwareIntakeProxyPair.views.json)
rendered the member cards and five external connections on the pinned CLI. Selecting
`cacheVolume/contents` inherited from the logical model needed `-project-dir` to include
that file. The contextual `cacheIo` edge failed in both modes. Keep the two usages and
their distinct external connections in `controlled-proxy-pair`. Show the common internal
connections once on the VM definition. Check the selected member count and bindings
in the native gate.

**Earlier workaround.** A named connection redefinition inside each selected VM,
`connection <'HL-PRODUCT-CACHE-IO-1'> 'Cache I/O' :>> VirtualCacheGuest::cacheIo connect 'Linux guest OS'.cacheMount to scsi1.access;`,
passed native validation at fingerprint
`cf33c2318e7c1fa68e78bbf17613adbdc69100c91aa5832dd43c0a2e2706a02d`. The pinned CLI
reported `model identity "HL-PRODUCT-CACHE-IO-1" not found` in both `controlled-proxy-pair`
and `cache-guest-realization`. The earlier drawing bound separate drawable connections to
the inherited ones.

The separate `cache-service` constraint limitation remains. In an isolated copy replace
the `HL-REQ-VM-LOSS` node with `HL-VM-DEPLOYMENT-ALLOWED` and omit its incident edges.
Project rendering reports `node kind "constraint" not supported by presentation renderer`.
Use the native requirement and `members[memberCount]` in the view and evaluate the
predicate in the native gate.

### Two direct supertypes hide a guest's own OS in saved views

On 2026-12-15 both [official Linux builds listed above](#cache-connections-and-member-count)
failed to select a member declared inside a type with two direct supertypes. This case
requires no connector, external package or redefinition.

In an empty Linux scratch directory with the [publication environment](publication.md#publish-and-check),
run the following comparison. The first render is expected to fail on the affected builds.

```bash
mkdir direct named
cat > direct/Guest.sysml <<'SYSML'
package Probe {
    part def Base;
    part def Derivation;
    part def Guest specializes Base, Derivation { part 'Linux guest OS'; }
    part <'A'> 'cache-1' : Guest;
}
SYSML
cat > direct/vm.json <<'JSON'
{"version":2,"views":[{"id":"vm","title":"VM","owner":".","subject":"Probe",
  "presentation":true,"width":450,"height":340,"nodes":[
    {"element":"A","x":20,"y":40,"width":410,"height":270},
    {"element":"occurrence:A#Linux%20guest%20OS","parent":"A","x":65,"y":125,"width":315,"height":120}
  ],"edges":[]}]}
JSON
sed 's/part def Guest specializes Base, Derivation/part def Shared specializes Base, Derivation;\n    part def Guest specializes Shared/' \
  direct/Guest.sysml > named/Guest.sysml
cp direct/vm.json named/vm.json
for variant in direct named
do
  (
    cd "$variant" || exit 1
    "$SKYVIEW_BIN" lint -project-dir . -toolchain "$SKYVIEW_SYSML_HOME" -report lint.json &&
      "$SKYVIEW_BIN" render -in Guest.sysml -views vm.json -view vm -out vm.svg
  ) || printf 'Check failed in %s\n' "$variant"
done
```

**Expected.** Both variants show the OS inside `cache-1` and preserve both specializations.
**Observed.** Both passed the pinned 2026-04 native check with zero diagnostics.
The direct render returned `member "Linux guest OS" not found in Probe::cache-1`.
The named variant rendered the OS. Adding `-project-dir .` to the v0.14.0 render kept
the same outcomes. Replacing the OS name with plain `linux` in the direct model and
selector still failed.

To test the workaround's limit, give `Base` a member `part one;` and `Derivation` a
member `part two;`. In each view try `occurrence:A#one`, then `occurrence:A#two`.
On v0.14.0 both variants found `one` and neither found `two`. A fix should preserve
the guest's own members and the unambiguous members of both supertypes.

**Homelab impact.** Making [VirtualCacheGuest](../../architecture/model/software-intake/solution/SoftwareIntakeProductArchitecture.sysml)
specialize `PlatformProductArchitecture::LinuxVirtualGuest` and
`PlatformLogicalArchitecture::TemplateDerivedGuest` directly caused `controlled-proxy-pair`
to report `member "Linux guest OS" not found in SoftwareIntakeProductArchitecture::referenceExample::cache-1`.
The [shared TemplateDerivedLinuxGuest type](../../architecture/model/platform/PlatformProductArchitecture.sysml)
retains both specializations. Its cache subtype declares the OS once for both VM usages.
Check both supertypes in the native model even when the pair renders.

### Beta.2 development check for inherited template and guest parts

**Build checked on 2026-12-15 at 14:01 UTC.** The Linux amd64 executable serving
`127.0.0.1:8081` came from `development-builds/beta2-155.ISrG2oSB`. Its own version
was `v1.0.0-beta.1`, channel `beta`, `official=false`, modified revision
`b68b3f703012f882a2f831f19066f4b58268d973`, built at `2026-12-15T13:15:25Z` with Go 1.27.5.
Executable SHA-256 was `d911beefd0a53c8128045c14899d425324949111fb20e2a7b43b0b1e2d5529ea`.
These are offline CLI results for that development build. See the separate
[workbench observations](#selected-cache-membership-in-the-local-workbench).

**Retest at 14:16 UTC.** The server changed to `development-builds/beta2-guide.itIbUaHq`.
The new Linux amd64 executable reports the same unofficial version, modified revision
and Go version, built at `2026-12-15T14:08:27Z`. Its SHA-256 is
`fd62260e80d9caa7451d1095fa62ead1bf5c234a725bdea964d566d778147a95`.
Replaying the same ten selections on both executables produced the same results.
The two outer clone dependencies, pair cards, definition connector and named
supertype rendered. The two inner clone dependencies, inherited cache connection,
direct two-supertype member and nested port did not. The five native inputs passed
the 2026-04 check. The clone input fingerprint is
`08b0d41e30f67b00e74e5ec55b2da8711893b4b5c4d0986904b7d4bcba0bef91`.

**Third build.** The same ten CLI selections reproduced all five failures and all
five controls on `beta2-guide-actions.uDlXNVVn`, built at `2026-12-15T14:27:22Z`.
This Linux amd64 executable also reported unofficial `v1.0.0-beta.1`, the same modified
revision and Go version. Its SHA-256 was
`c5ae3848b1e77509698f9c4786dcfcc0a15fafa4492157e9ddf4437b4e09d92e`.

In a fresh Linux shell with the [native toolchain](publication.md#publish-and-check),
identify the running process and substitute the PID shown by `ss` for `8045`.
Keep the publication shell on its pinned CLI.

```bash
ss -ltnp sport = :8081
export SKYVIEW_BIN=/proc/8045/exe
readlink "$SKYVIEW_BIN"
"$SKYVIEW_BIN" version -json
sha256sum "$SKYVIEW_BIN"
```

Rerun the two examples above in separate empty directories. All three native inputs
passed the 2026-04 check with zero diagnostics. The [pair and definition](#cache-connections-and-member-count)
controls rendered. All lookup results matched the release table, including the
`occurrence:A#cacheIo` endpoint failure. The [two-supertype example](#two-direct-supertypes-hide-a-guests-own-os-in-saved-views)
still lost the OS in the direct variant. The named variant restored the OS. Both could
select `one` and neither could select `two` in the additional member check.
The separate [nested port example](#route-a-native-feature-chain-connector-to-its-selected-nested-part)
still failed with `edge WIRE endpoints differ from native model`.

**Clone dependency test.** Run in a third empty directory to distinguish a dependency
declared outside both types from an inherited connector declared inside a type.

```bash
cat > CloneProbe.sysml <<'SYSML'
package CloneProbe {
    part def OS { part agent; }
    item def Image { item software; }
    part def Guest { part os : OS; part disk; }
    item def Template { item image : Image; part disk; }
    part <'VM'> vm : Guest;
    item <'TPL'> gold : Template;
    dependency <'COPY'> cloneBoot from vm::disk to gold::disk;
    dependency <'INSTALL'> provisioned from vm::os::agent to gold::image::software;
}
SYSML
"$SKYVIEW_BIN" lint -project-dir . -toolchain "$SKYVIEW_SYSML_HOME" -report lint.json
python3 - <<'PY'
import json, os, subprocess
from pathlib import Path

nodes = []
for root, member, leaf, x in [('VM', 'os', 'agent', 20), ('TPL', 'image', 'software', 690)]:
    path = 'occurrence:' + root + '#'
    nodes.append(dict(element=root, x=x, y=40, width=420, height=460))
    nodes.append(dict(element=path+'disk', parent=root, x=x+40, y=112, width=330, height=92))
    nodes.append(dict(element=path+member, parent=root, x=x+40, y=225, width=330, height=230))
    nodes.append(dict(element=path+member+'/'+leaf, parent=path+member,
                      x=x+70, y=303, width=260, height=110))

for name, key, a, b, y in [('disk', 'COPY', 1, 5, 157), ('agent', 'INSTALL', 3, 7, 356),
                           ('outer', 'COPY', 0, 4, 157), ('outer-agent', 'INSTALL', 0, 4, 356)]:
    src, dst = nodes[a], nodes[b]
    edge = {'element': key, 'from': src['element'], 'to': dst['element'],
            'points': [[src['x']+src['width'], y], [dst['x'], y]], 'label': [562,y-20]}
    view = dict(id='vm', title='Clone', owner='.', subject='CloneProbe',
                presentation=True, width=1200, height=560, nodes=nodes, edges=[edge])
    Path(name+'.json').write_text(json.dumps(dict(version=2, views=[view])))
    result = subprocess.run([os.environ['SKYVIEW_BIN'], 'render', '-project-dir', '.',
                             '-in', 'CloneProbe.sysml', '-views', name+'.json',
                             '-view', 'vm', '-out', name+'.svg'])
    print(name, result.returncode)
PY
```

The native check passed with zero diagnostics. The renderer rejected `disk` and
`agent` with `edge COPY endpoints differ from native model` and
`edge INSTALL endpoints differ from native model`. Both outer controls rendered
all eight cards but drew the dependency between the VM and template borders.
Single-file rendering gave the same results. Selecting just one disk and the opposite
container also failed.

**Acceptance.** Draw `COPY` from the VM disk to the template disk and `INSTALL` from
the guest OS agent to the image software. Keep each endpoint's containing usage.
In [the intake views](../../scripts/skyview/SoftwareIntakeProxyPair.views.json)
keep the whole-VM clone links in `cache-full-clones` and the shared guest internals
in `cache-guest-realization`. Inspect the individual disk and device dependencies in
[the native solution](../../architecture/model/software-intake/solution/SoftwareIntakeProductArchitecture.sysml).
An outer arrow alone cannot establish which device was copied.
In `verified-publication-guest-realization` the guest disk points at the source
template border even when its inherited disk is visible. Compare the direct
declarations in [the Platform view](../../scripts/skyview/PlatformGuestTemplates.views.json)
and `cache-guest-realization`, which can show their actual endpoints. Keep those
declarations shared across both intake tiers.

<a id="2-saved-views-cannot-select-sibling-file-declarations"></a>

## 2. Sibling declarations need project context

**Pinned CLI, 2026-12-15.** In an isolated intake project, add the node
`SoftwareIntakeLogicalArchitecture::DisposableCache` to a saved view in
`SoftwareIntakeProductArchitecture.sysml`. With both files in the project,
v0.14.0 `render -project-dir .` selected that declaration. Rendering just the
product file reported `model identity "SoftwareIntakeLogicalArchitecture::DisposableCache" not found`.
This check covers offline selection. The original API result follows.

**Original v0.10.1 finding.** Project parsing resolved external types and references.
View selectors searched only the active file's `Elements`.

**Reproduce:** Anchor a non-saving view preview in
`architecture/model/platform/PlatformProductArchitecture.sysml`, selecting
`HL-PROXMOX-HOST-A` and `HL-PRODUCT-IDP-DB`. Actual API result: **422**,
`model identity "HL-PRODUCT-IDP-DB" not found`. The latter exists in
`ControlServicesProductArchitecture.sysml` in the same project.

**Acceptance:** A saved view can select unambiguous declarations from sibling files,
including qualified names and unique short names. Preserve each element's owning
source file, native identity and navigation; foreign-file editing must still respect
ownership/revision checks. Match offline project rendering.

**Earlier workaround.** The owning view file declared bound references together.

## 3. Native allocation syntax loses endpoints and cannot render allocation edges

**Finding:** Valid native declarations such as
`allocation <'HL-PLACE-LAB-A'> allocate ...'Lab KaaS'.memberA to virtualization.hostA;`
are projected as allocation elements named `allocate`, with null source/target IDs,
skipped-token/duplicate-name warnings. Saved-view validation then explicitly rejects
allocation edge kinds; only dependency, connection and flow are supported.

**Reproduce:** Read PlatformProductArchitecture's parsed allocation
`HL-PLACE-LAB-A`, then try selecting it as a saved-view edge between its modeled
member and runtime. Its endpoints are unresolved and its kind is unsupported.

**Acceptance:** Parse native anonymous/named allocation usages, qualified feature-path
endpoints and source spans; resolve contextual members without losing their usage
context. Render an allocation-specific relation preserving direction and semantics.
Do not label it as composition or replace it with an invented dependency.

**Current workaround:** Retain authoritative allocations undrawn. Source-backed host
annotation frames express the selected placement in the focused view.

## 4. Accepted presentation fields are silently ineffective

**Finding:** `nodes[].labels`, `nodes[].shape`, `nodes[].detail`, and
`edges[].caption` are accepted by the portable schema. The native saved-card renderer
does not apply them: `savedNativeNode` uses dimensions/child clearance and calls
`nativeNode`; connector labels come from native names. There is no separate working
node `caption`/`title` override in this schema.

**Reproduce:** Add a presentation label to a selected node, select `shape: "cylinder"`,
or change `detail`; inspect `internal/views/node_glyph.go:savedNativeNode` and the
resulting card. The fields change serialized metadata but are not consumed by drawing.
Likewise, an edge caption does not replace/supplement the native label.

**v0.13.0 follow-up:** A saved `edges[].caption` now appears after the native relationship name.
For example, set the caption to `Scoped queries` on a dependency named `Scoped index query` and
render the saved view. The label becomes `Scoped index query · Scoped queries`. A display-only
label that replaces the visible edge text while preserving the native relationship name and ID
is still unavailable. This is the remaining caption scope of this issue.

**Acceptance:** Either implement and document these fields or explicitly reject/report
unsupported settings; never silently accept an ineffective edit. Preserve native
identity/tooltips and port geometry. Make label/caption presentation distinct from
renaming a native element.

**Deduplication:** Attach the `detail`/compartment portion to the existing native
compartment-visibility/properties backlog item. Do not create another generic
"show compartments" issue. Labels/shape/caption are the additional scope here.

**Current workaround:** Use meaningful native reference names and labeled annotation
frames; size native cards to the supported content. No fabricated SVG captions.

## 5. Offline rendering has no complete-project input

**Resolved in v0.13.0.** `render -project-dir` resolves sibling model files in an offline snapshot.
The [project-aware publication path](publication.md#publish-and-check) uses this for the Intake
view. The original observation below describes the earlier renderer.

**Finding:** `render -h` exposes `-in` for one source. There is no `-project-dir`.
The `-url/-project/-name` flags belong to import/export operations; they do not make
`render` load the server's project. `export` downloads source/sidecar, not an SVG.

**Reproduce:** Inspect the render flags or render a source whose selected declarations
live in sibling files. A generated scratch concatenation of all 20 sources rendered
cross-file declarations successfully, but changed the embedded source hash and did
not solve live selector/contextual-instance limits.

**Acceptance:** Add an explicit project-directory/manifest rendering mode that uses the
same project model as the API, preserves per-file provenance and produces reproducible
SVGs without authoring duplicated aggregate models. Clearly scope server export flags.

**Current workaround verified:** A single bound-reference view context, with compact
cards and explicit nested volume refinements, rendered from that file alone with the
old CLI. Its SVG exactly matched the current project-aware API preview.
Evidence: `.tmp/skyview/bound-reference-probe/report.json`, `api.svg`, `cli.svg`;
SHA256 `9dbbcedb6259241b010f86dddbe50a837db59c857baebfe82e324df2a5ced74e`.

**Full-view reproduction:** The 36-node placement later exposed the same project-loading
gap on its three `ServerEquipment` references. The API resolved the inherited
`attachment : PhysicalAttachment` port and drew two 5×5 port markers per physical-host
card; the single-file CLI omitted all six rectangles. Every node identity, text, frame,
coordinate and embedded source/view hash matched. This was an actual drawing difference,
not a metadata-only hash mismatch. API SHA256 `89b8dfdd178a838921b35e7a6be6142712b70a281afecb9f4c01c55388e07ae6`;
CLI SHA256 `2b6a119a797c3417dcbcf4e40fc2ff9b0e4c2d7ceb3ab905cfcfed3b61aad468`.

**Typed workaround verified in scratch:** Explicitly refine the same inherited port
inside each bound physical-host reference:

```sysml
port attachment : PlatformLogicalArchitecture::PhysicalAttachment
    :>> PlatformLogicalArchitecture::ServerEquipment::attachment;
```

This preserves the existing port contract, reference typing and host count. With all
three refinements, the complete 36-node API and old-CLI exports were byte-identical:
SHA256 `3e5832a840814cb71f8611634ed5defa8ca49596d9c09108717fd58bb28ad454`.
Evidence: `.tmp/skyview/placement-port-probe/report.json`, `api.svg`, `cli.svg` and the
scratch context source. The owning 21-file model subsequently passed the full native
gate with zero findings, and all three saved live SVGs matched the pinned CLI outputs.
The final evidence is `.tmp/skyview/placement-finalization-20261205T162954.579066Z/report.json`.
Add this reproduction to issue 5, not a duplicate port-visibility issue.

**Additional Trust-interface reproduction:** The 28-file increment exposed the same inherited-port
gap in `system-overall`. `TrustService` specialized the sibling-file `TrustServices` contract, whose
`offlinePublicObjects` port is typed by `HomelabTrustAndEvidenceContracts::PublicTrustObjectInput`.
The project-aware API drew two 5×5 `diagram-card-port` rectangles on the `HL-TRUST` card; the
single-file CLI omitted both. Their local positions were `(1,47.5)` and `(234,47.5)`. Those two
rectangles were the only non-stylesheet XML difference; selected nodes, relationships, endpoints,
text and other geometry agreed. The 394-byte output difference comprised these 218 glyph bytes
plus the independently characterized 176 bytes of unused cross-version CSS.

Before refinement, API SHA256 was `0f29e0a66c998ff7214325ac178e4cc8a0827819326ff114ad7c764996aa4f73`,
versus CLI `ef7c9c4867acdc8a54ba1c1e11099a6b1eed6f8946f7b26ac154da483c9ecc04`.
The live app was v0.11.0, clean revision `b428c0b42d3bdb13456ca17a06d13fa8e055f966`, executable
`8b71b715a3df576a7a56fa1887170098c9de92616ada096589d5913b32d73a65`; the CLI retained the
unchanged v0.9.0/`4e362c6` pin. The imported 28 sources were byte-exact and all eight non-model
files were unchanged. Retain the failed comparison at
`.tmp/skyview/whole-system-refresh-20261205T204601.241999Z/first-refresh-render-parity-failed.json`.

The bounded workaround explicitly refines that same inherited port in its existing specialization:

```sysml
part def TrustService specializes HomelabCapabilityArchitecture::TrustServices {
    port offlinePublicObjects : HomelabTrustAndEvidenceContracts::PublicTrustObjectInput
        :>> HomelabCapabilityArchitecture::TrustServices::offlinePublicObjects;
}
```

This adds no second interface or authority and changes no layout. Complete native validation,
selected-configuration assessment, publication and stale-output checks passed on the final 28-file
source SHA256 `9a29a4353af696561f2703b4633c56604b7bd52f60de4691291d542c71dbcdb6`.
Following the conditional one-file project refresh, all four API/CLI exports agree in non-stylesheet
XML; strict byte equality remains failed solely for the known unused 176-byte CSS difference.
The app and every presentation/metadata file remained unchanged. Follow-up evidence is under
`.tmp/skyview/whole-system-port-refinement/`. This is another issue 5 reproduction, not a new
port-visibility feature request or a claim that complete-project rendering has been implemented.

**2026-12-06 configuration renderer follow-up:** Before the audit-receipt refresh, the local
v0.12.0 build at revision `b95ce7c` rendered the Ceph configuration card with these labels:

```text
storageHostIndices : Integer[storageHostCount] ordered
osdCountsByHost : Integer[storageHostCount] ordered nonunique
```

The pinned v0.9.0 export emits only the attribute names and `Integer` types. Compare the
`HL-CFG-CEPH-TYPE` card of the same `configuration-design` selection in these two builds.
The [source declaration](../../architecture/model/platform/PlatformConfiguration.sysml)
contains both qualifiers. The two expanded text nodes add 62 bytes beyond the pre-existing CSS
difference. Other content and geometry agree. The receipt refresh preflight retained the raw
parity failure, qualified only that exact existing artifact pair, and separately checked the
live SVGs against their sealed pre-refresh bytes. Evidence:
`.tmp/skyview/receipt-refresh-20261206T130623.824734Z/snapshot-report.json`.

### Cross-file port items lose saved-flow endpoints

This is a port-item endpoint case for the offline complete-project renderer. Verified with official
SkyView v0.9.0, revision `4e362c6193861f718708cecd30b8d4bfd583b672`.

Save these two model sources separately.

```sysml
package ExampleEvidencePorts {
    item def Record;
    port def EvidenceOut { out item records : Record; }
    port def EvidenceIn { in item records : Record; }
}
```

```sysml
package ExampleEvidenceExchange {
    part <'EXAMPLE-EXCHANGE'> exchange {
        part <'EXAMPLE-PRODUCER'> producer {
            port output : ExampleEvidencePorts::EvidenceOut;
        }
        part <'EXAMPLE-INTAKE'> intake {
            port input : ExampleEvidencePorts::EvidenceIn;
        }
        flow <'EXAMPLE-RECORD-FLOW'> 'Evidence record'
            from producer.output.records to intake.input.records;
    }
}
```

Save the first source as `ExampleEvidencePorts.sysml`, the second as
`ExampleEvidenceExchange.sysml`, and this view as `EvidenceExchange.views.json`.

```json
{"version":2,"views":[{"id":"evidence-exchange","title":"Evidence exchange","owner":".","subject":"EXAMPLE-EXCHANGE","width":730,"height":210,"presentation":true,"nodes":[{"element":"EXAMPLE-PRODUCER","x":25,"y":54,"width":243,"height":108},{"element":"EXAMPLE-INTAKE","x":460,"y":54,"width":244,"height":108}],"edges":[{"element":"EXAMPLE-RECORD-FLOW","from":"EXAMPLE-PRODUCER","to":"EXAMPLE-INTAKE","points":[[268,103],[460,103]],"label":[366,82]}]}]}
```

```sh
skyview render -in ExampleEvidenceExchange.sysml -views EvidenceExchange.views.json \
  -view evidence-exchange -out crossed.svg
cat ExampleEvidencePorts.sysml ExampleEvidenceExchange.sysml > SameFileControl.sysml
skyview render -in SameFileControl.sysml -views EvidenceExchange.views.json \
  -view evidence-exchange -out control.svg
```

The first invocation exits 1 with `edge EXAMPLE-RECORD-FLOW endpoints differ from native model`.
The same-file control exits 0 and renders the directed flow using the same view. A project-aware
offline export should use the existing typed endpoints and attachment positions across file
boundaries. On Homelab the two existing archive flows still specify approved evidence projections
and protected checkpoint copies. The published operations view selects the original dependencies,
and the retained guide figures show the delivery direction and sequence.

The official 2026-04 validator passes the two-file project with zero project and library
findings. The verified projection failure is limited to the pinned offline renderer.

## 6. Enhancement: independent intersecting swimlane guides

**Finding:** Saved presentation validation rejects overlapping sibling annotations.
This prevents a host-column × global-tier-row matrix: an actual attempted layout
failed with `overlapping siblings host-c-vault-row and host-c-placement`.
The rule correctly protects ownership layouts; intersecting presentation guides are
a separate, useful capability.

**Acceptance:** Support explicit non-owning row/column guides (or another documented
matrix layout) without giving one native node several parents, duplicating nodes,
or implying composition/hosting solely from frame overlap. Retain ordinary overlap
checks for owned containers and interactive node placement.

**Current workaround:** Separate nested tier/service annotation rows within each host
column; no crossing annotation siblings. Treat this as a matrix-view enhancement,
not evidence that allocation means ownership.

## 7. Native standard sum can produce no value

**Attribution:** Official 2026-04 Pilot execution through the unchanged SkyView adapter
SHA256 `2a7be77fa065e8eadcd495f2d1e0ef1fecbb75a446632de4952242ec42a247ee` and kernel
SHA256 `7d6f1f2d555ddde2538a2b4f726709ba261567aa6c7eb172ad7db762d01efbaf`.
This is not a defect in the architecture's arithmetic or the partial drawing parser.

**Reproduce:** Evaluate these native calculations independently through that adapter:

```sysml
package EvaluationProbe {
    calc def Sum {
        return : ScalarValues::Integer = IntegerFunctions::sum((1, 1, 1));
    }
    calc def Guard {
        return : ScalarValues::Boolean = IntegerFunctions::sum((1, 1, 1)) == 3;
    }
}
```

**Expected / actual:** `Sum` should return 3; it produces `evaluationError` because no
single finite value is returned. `Guard` should return true; it returns false instead
of propagating the failed subexpression. Distinct `(1,2,3)` inputs and
`NumericalFunctions::sum0` reproduce the missing scalar. Negative-only checks can
therefore appear successful while the actual predicate is not evaluated correctly.

**Acceptance:** Correct/upstream the standard-function execution or explicitly return
not-evaluable/error through enclosing expressions. Preserve legitimate false verdicts.
Cover repeated/distinct values, positive/negative predicates and error propagation.

**Verified workaround:** Canonical `NumericalFunctions::sum` returns 3 and 6 for the
same Integer sequences. Only the function qualification changed; count types,
distribution inputs and invariant formulas remain. No Python arithmetic duplicates
the policy. Local evidence is under `.tmp/skyview/native-primitive-probe/`; original
failed actual-model reports remain in `native-configuration-cases-before-sum-fix-*`.

## 8. Native replica distinctness can return an unsafe true

**Attribution:** Official Pilot execution, confirmed with a fresh JVM and the
unmodified pinned adapter. It is not a cross-case batching artifact. The exact
internal binding/indexing cause remains unconfirmed; do not describe it as a proven
general closure-capture failure.

**Reproduce:** In the original order-independent predicate after correcting sum,
evaluate `PlatformConfiguration::EvaluateReplicaPlacement(3,3,(1,1,3),3,2,(1,1,1))`.
Its explicit pairwise uniqueness guard is
`i == j or storageHostIndices#(i) != storageHostIndices#(j)` inside nested `forAll`.
**Expected:** false, because two entries designate host 1. **Actual:** true, with zero
native diagnostics. Native AST inspection confirms the intended operator structure.
A named `OccursOnce` helper also failed to repair the complete predicate, despite
returning correct Booleans in isolation.

**Acceptance:** The original order-independent predicate must accept distinct and
permuted host indices, reject duplicates/domain/length/copy violations, and preserve
independent bindings across repeated and nested calls. Unsupported execution must
report unknown/error rather than an unsafe true. Use fresh-process regression cases.

**Approved workaround:** The model now requires ascending canonical storage-host
indices, with OSD/copy vectors in that same order. One indexed `forAll` checks domain,
strictly increasing indices and per-host copy limits together. Both size checks, sum
and durability guards remain. This is a documented representation rule; an unsorted
physical host set is not described as unsafe. The actual-model checks use
[the native harness](../../scripts/skyview/check_configurations.py) and
[literal regression inputs](../../scripts/skyview/configuration-cases.json), without
another parser or copied policy. They do not prove commissioned placement or runtime HA.

Evidence: `.tmp/skyview/native-primitive-probe/fresh-duplicate-control/report.json`,
`named-freeze/report.json` and `single-forall-canonical/report.json`; the latter's
seven positive/negative cases all use fresh native processes. The owning task's
maintained suite separately checks the final authoritative source.

## 9. Enhancement: native sequence arguments and CLI evaluation

**Verified boundary:** The current API accepts a simple qualified calculation name
and finite numeric/Boolean arguments. Structured JSON sequence arguments are rejected;
the source request validator documents at most 32 scalar arguments. The adapter selects
calculation definitions rather than constraint definitions directly. The CLI has no
calculation command. This is an interface enhancement, not an absence of native evaluation:
thin native calculation wrappers already invoke the authoritative constraint predicates.

**Reproduce:** Submit a non-saving `/api/projects/{project}/files/{model}/calculate`
request with `{"name":"Example::Check","arguments":[[1,2]]}`. The current request
validator rejects the array argument. `skyview calculate` is an unknown command.
The API implementation is `internal/standards/calculation.go` and
`internal/server/calculation.go` in SkyView.

**Acceptance:** Add a versioned offline/project evaluation command and/or typed API
support for literal sequences and predicates. Use the official semantic model, preserve
source/tool provenance, reject code injection, and distinguish true/false/not-evaluable.
Keep the supported thin-wrapper route available.

**Current workaround:** Generated test resources contain only literal invocations of
the wrappers in [PlatformConfiguration.sysml](../../architecture/model/platform/PlatformConfiguration.sysml).
The existing pinned adapter executes them. JSON is test data, not another model or
an implementation of quorum/storage policy. These examples select no worker/OSD
inventory, accepted site variant or runtime result. See [publication](publication.md)
for the separate complete-project gate.

## 10. Valid configuration syntax produces projection warnings

**Attribution:** SkyView's partial projection parser, separate from the official
Pilot's execution issues above. The owning native source validates with zero findings.

**Reproduce:** Run `skyview inspect -in
architecture/model/platform/PlatformConfiguration.sysml`.
Both the pinned `4e362c6` CLI and the then-local v0.10.1 CLI report **35 projection
diagnostics (3 errors and 32 warnings) and 22 unsupported ranges**, projecting 57 elements from source SHA256
`8e1fe69db41878e13697e2f33283dcdea424cab59c3492a1aebe6be8764933bb`.
Examples include skipping valid `ordered` modifiers, skipping `<` before an asserted
constraint's short name, and fictitious duplicate names `constraint` for separate
anonymous assertions. The source also uses native nonunique count sequences and
parameter-dependent multiplicities.

**Acceptance:** Preserve these native semantics, modifiers, stable identifiers and
source spans. Recognize asserted-constraint usages without inventing a shared element
named `constraint`. Unsupported expression bodies may be clearly marked as projection
limits; they must not invent name/type defects in a natively valid model. Keep the
official native gate authoritative.

**Current workaround:** Keep the native constraints and symbolic multiplicities intact;
use supported part-definition cards as a compact entry and read/evaluate the native
source for the formal predicates. Do not remove IDs or nonunique flags to silence
warnings. This is distinct from the existing compartment-visibility backlog.
Evidence: `.tmp/skyview/configuration-projection/pinned-inspect.json` and
`current-inspect.json`.

**Additional declared-order instances:** In the retained first 28-file refresh, the configuration
file added four projection warnings and the logical platform added one for native ordered host
slots. These remain this grammar/qualifier category. Keep the constraints, ordering and typed
multiplicity bindings; an incidental tuple evaluation order is not a substitute for native
`ordered` semantics. The complete native gate remained zero findings. The imported snapshot's
diagnostics are retained in `first-refresh-render-parity-failed.json` under the issue 5 refresh
evidence directory; those historical counts do not claim a warning-free current projection.

### Conditional as an operand of `and`

Pinned CLI v0.9.0 (`4e362c6`) repeats the subset projection warning for the scoped TLS access guard.
Save `ConditionalOperandProbe.sysml` and run `skyview inspect -in ConditionalOperandProbe.sysml`.

```sysml
package ConditionalOperandProbe {
    part probe {
        attribute routeOk : ScalarValues::Boolean = true;
        attribute scoped : ScalarValues::Boolean = true;
        attribute peerOk : ScalarValues::Boolean = true;
        attribute accepted : ScalarValues::Boolean = routeOk and (if scoped ? peerOk else true);
    }
}
```

Expected projection accepts the Boolean expression. The pinned inspect command reports
`Expected ')' in expression`. The official native pilot accepts the affected Homelab expression.
The saved Runtime Trust view renders its selected nodes and flow separately. Keep the existing
native guard and treat this as another example of the same projection issue.

### Optional selections and null checks in the local workbench

Observed 2026-12-15 in the local **unofficial** SkyView v0.16.0 workbench,
revision `0c3e57444834a23d37de0f2bb7ec8b5c4ee3256d`, executable SHA-256
`251909cb29e380b36ee49afccbf4aea944f5bd31de32ce29161ef85fd0aa487b`.
This observation concerns the workbench's saved-file projection. Publication uses the
independently pinned v0.14.0 CLI and 2026-04 native validator.

1. Open [the selected intake solution](../../architecture/model/software-intake/solution/SoftwareIntakeProductArchitecture.sysml)
   and inspect **Issues**. Compare the first `if publisherFinding === null ? false else`
   branch at 375:35 with its source. Seven optional-value comparisons at lines 375, 381, 392,
   398, 411, 419 and 423 report `Expected an expression operand`. Line 439 reports an
   unresolved `null`. The current 90-source native check has zero findings for model hash
   `16801a1f2fad9606fbc29e7e246e2cc2bd8ae50d963039120903d34e164b3f24`.
2. Open [the platform provider](../../architecture/model/platform/PlatformProductArchitecture.sysml).
   The checker skips `guestSdn` in `variation part guestSdn[0..1] : ProxmoxSdnGroups` at 173:24
   and reports `Expected ')' in expression` on the existing range/iteration at 276:15.
   The related network plan reports an unresolved `Parts::Part` at 191:77, matching the
   [library namespace limitation](#14-concerns-framing-and-library-namespaces-are-not-faithfully-projected).
3. Expect the workbench to preserve optional variants, identity comparisons and empty values
   or identify unsupported syntax without assigning a native error. Keep source semantics intact.
   Model scope still exposes the services under the cache OS and the four VNets under Services.
   Use the pinned native check and the saved `cache-guest-realization` and
   `guest-attachment-variants` views for the release review.

### Selected cache membership in the local workbench

On 2026-12-15 the same [local v0.16.0 workbench](#optional-selections-and-null-checks-in-the-local-workbench)
on Linux amd64 reproduced an additional tuple parsing problem. Import the review ZIP, expand
[the selected intake solution](../../architecture/model/software-intake/solution/SoftwareIntakeProductArchitecture.sysml)
and open `cache-service` followed by `controlled-proxy-pair`. Inspect the saved-file issues
for this member binding in `referenceExample`.

```sysml
part :>> members = ('cache-1', 'cache-2');
```

Expect the two named subsets to form the selected collection. The workbench reports
`Expected ')' in expression` at 112:38 on the comma. Its other seven errors and one warning
are the optional-value cases above, now at lines 412, 418, 429, 435, 448, 456, 460 and 476.
The pinned native validator accepted all 90 sources at fingerprint
`d87d4e8a5203f8a2328484d82c1ee0c118468080c1cde8f9ad3a0b04ab5dc9e2`. The selection check
resolved both member IDs, keys and the count parameter. The native fixture returned two
for the selected collection size. Both diagrams opened with their intended contents.
Keep the tuple and check the native selection before accepting a change. Retest the tuple
and optional expressions independently when the workbench changes.

**Full-clone review on 2026-12-15.** The local Linux amd64 server on port 8081 identified
itself as unofficial `v1.0.0-beta.1`, modified `b68b3f703012f882a2f831f19066f4b58268d973`,
executable SHA-256 `d911beefd0a53c8128045c14899d425324949111fb20e2a7b43b0b1e2d5529ea`.
In the imported project open `controlled-proxy-pair`, `cache-guest-realization` and
`cache-full-clones` under the same file. The saved-file check reports the comma at 137:38,
seven operand errors on lines 399, 405, 416, 422, 435, 443 and 447 and a `null` warning
at 463:107. Native validation returned zero findings for 90 files at
`619bdaaf7bf0e6c25685dbba4811b5914c598053b0437e1289e43ac4d58185f6`. Both Squid cards
identified the same declaration under `VirtualCacheGuest`. Both full-clone links and both
guest disk sets rendered. Preserve the shared declaration and test contextual edge rendering
separately from these expression diagnostics.

**Shared Platform template review on 2026-12-15.** The local service changed between
the second and third [development builds](#beta2-development-check-for-inherited-template-and-guest-parts)
during the browser review. Retest the saved-file diagnostics in a fresh session on
one identified build. With the 91-source project at native fingerprint
`d90dff9e63a68e97b0ee9296c7b0c63ea84982feaee59e2749525e6fd78262fe`,
open `cache-full-clones` and the Issues menu. The tuple error is now at 129:38,
the operand errors at lines 374, 380, 391, 397, 410, 418 and 422, and the `null`
warning at 438:107. Native validation reported zero findings. Both cache cards
resolved Squid and keepalived through `VirtualCacheGuest`. Both tiers' guest views
resolved `PlatformGuestTemplates::ManagedLinuxGuestOperatingSystem::'QEMU guest agent'`.
The new `managed-linux-template` view opened without projection issues.

### Software Intake messages and conditional branches

Observed 2026-12-15 with the [local v0.16.0 build above](#optional-selections-and-null-checks-in-the-local-workbench)
on Linux amd64, clean revision `0c3e57444834a23d37de0f2bb7ec8b5c4ee3256d`, executable SHA-256
`251909cb29e380b36ee49afccbf4aea944f5bd31de32ce29161ef85fd0aa487b`.

1. Import the Homelab review ZIP. From System Overall open **Software Intake | Logical
   service boundary**, then expand [SoftwareIntakeFunctionalArchitecture.sysml](../../architecture/model/software-intake/SoftwareIntakeFunctionalArchitecture.sysml).
   Open **Software Intake | Operating without Tier 2** (`intake-continuity`) and inspect
   **Issues** for the saved file. Locate this passage inside the HTTP action.

   ```sysml
   first start;
   then message <'HL-HTTP-CLIENT-REQUEST'> httpRepositoryRequest of IntakeRetrievalRequest
       from updateClient.requestSent to policyProxy.requestReceived;
   then action checkAdmission;
   ```

2. Expect the message and both event endpoints to survive the succession. The workbench
   reports `Expected ';' or a body after succession` at 154:22 and 244:22 for the HTTP
   and CONNECT messages. Both passages already exist in `5474f3f`. Of 24 warnings, two
   concern the new constraint input at 6:9 and 6:12. The others concern message endpoints,
   conditional branches and references into those branches. Check the input and nested
   allocations separately when reducing this case. A common cause remains unconfirmed.
3. The 2026-04 native check passed all 90 sources with zero findings for model fingerprint
   `446b523d7750686dbe94d8a30a52dc98a6093195b1865f1629c45b9406713043`.
   The [pinned v0.14.0 export](../../architecture/generated/software-intake/SoftwareIntakeContinuity.svg)
   and workbench both show the nine selected nodes and eight dependencies. Use this view
   for the four operating decisions. Keep the native messages, guards and allocations for
   protocol review. Recheck both transports and the constraint input before closing this case.

## 11. Quoted outer bindings create false elements and break edges

**Attribution:** The pinned `4e362c6` SkyView projection parser, not the native
constraint evaluator. A valid binding statement is interpreted as another named
element; this changes dependency resolution even though the saved view is unchanged.

**Reproduce:** Inside the existing `Homelab` definition, with its typed configuration
and KaaS parts declared, use the standard outer binding:

```sysml
bind 'Lab KaaS'.configuration = configuration.lab;
```

**Expected / actual:** This binds the existing role's configuration; it must not
declare another `Lab KaaS`. The parser creates a bogus `kind: bind` element with the
real part's QName and ID suffix `Lab KaaS#2`. Services, Control and Hardware bindings
reproduce the collision. `HL-APPLICATION-RUNTIME` retains its Applications source ID
but loses the Lab target ID, and the unchanged overview export fails endpoint checks.

**Acceptance:** Parse binding relationships and their qualified/quoted feature paths
without introducing a name into the owning namespace. Preserve real role identities,
dependency endpoints and source spans. Add regressions covering the four bindings and
the overview edge; do not fix this by deleting the native binding or inventing a
replacement dependency.

**Verified workaround:** Put the equivalent typed configuration redefinition/value
binding inside each existing role. For example, retain that part's ID and other members:

```sysml
part <'HL-KAAS-LAB'> 'Lab KaaS' : KubernetesService {
    ref part :>> configuration = Homelab::configuration.lab;
}
```

Services/Control bind their corresponding configuration entries; Hardware binds
`Homelab::configuration`. The false duplicates disappear and the existing runtime
edge target again equals the real `HL-KAAS-LAB` element. Both pinned system-view
exports pass with the original saved selections, geometry and palette.

Evidence: `.tmp/overall-bind-probe/pinned-parser-proof.json` compares the unmodified
pinned parser before/after. Its before-source was reconstructed by the exact inverse
of the scratch patch; it is not claimed to be an archived original live import.
The scratch complete 23-file native gate passed with zero project/library findings.
The authoritative publication also passed all 23 files with zero findings, source
hash `9ae6d911bb6ee8fb0d6968a54a29ca2d7e6aa9c95f6b71be5c7ef5633b2febd0`.
See `.tmp/overall-bind-probe/native-validation.json` and the generated publication
manifest for the exact checked sources. No SkyView app/source changes were made.

**Additional unquoted workflow instance:** The first 28-file project refresh also reported
duplicate `artifact`/`outcome` names and unexpected `.` suffixes around standard bindings in
`HomelabChangeFunctionalArchitecture.sysml`, including `bind outcome.proposal = proposal;` and
bindings into `outcome.resultingState`. These extend the existing binding-projection category
beyond quoted names; they do not justify renaming valid features or deleting their bindings.

**2026-12-06 workflow follow-up:** The release/recovery update adds instances of the same dotted
binding and expression projection limitations. The functional file's live projection warnings
rose from 32 to 46, with no new diagnostic family or error. Examples include false duplicate
`restoredState` names at native `bind restoredState.scopeIdentity = retainedState.scopeIdentity`
and skipped `then` tokens around the guarded action. The 28-file native gate passed with
zero findings, and all four selected live views remained byte-identical across refresh. Retain the
valid bindings and guards. Before/after diagnostics are in the refresh evidence under
`.tmp/skyview/change-decision-refresh-20261206T113352.157315Z/report.json`.
The 28-file native gate passed with zero findings. The overview's local-binding workaround does
not establish that every workflow binding can be projected or graphically edited correctly.

**Remaining local-binding warnings:** The current System Overall workbench's active logical source
still reports three unresolved expression references: `Homelab::configuration.lab`,
`Homelab::configuration.services` and `Homelab::configuration.control`. Its typed local value
bindings preserve the native model and restore the selected endpoints, but do not make the partial
projection warning-free. Keep the native gate and source authoritative; do not flatten these paths
or remove configuration bindings merely to silence the overlay. These three active-file warnings
are distinct from the aggregate diagnostics of every imported file.

### 2026-12-06 Service access and artifact follow-up

The 31-file project passed native validation with zero project or library diagnostics. Against
the unchanged SkyView v0.11.0/b428c0b project, the new service-access source reports 72 projection
warnings and one informational notice. The new artifact source reports eight warnings. The
project entry adds three warnings about ambiguous dependency sources. The existing logical capability
and recovery requirements files retained their diagnostic counts, and all four live views
remained byte-identical across refresh. The source-scoped inventory is in
`.tmp/skyview/four-gaps-refresh-20261206T121254.627071Z/report.json`.

These are follow-up examples for the existing categories:

- **Allocation endpoints (3) and sibling scopes (2, 14).** Four allocations from the named
  service workflow to existing capability usages are marked ambiguous, including
  `allocate serviceAccess.route to HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Network enforcement'`.
  The new scenario also reports the known unresolved SYSMOD use-case and requirement types.
- **Workflow projection (10, 11).** Dotted action parameters and outcome bindings report
  fictitious duplicate names or unresolved references. Guarded successions also lose
  intermediate endpoints, for example `first validate; then decide;` with a guarded
  `then authorize` and an `else rejected` branch to `merge rejected;`.
  The registry's `if permitted ? retainedArtifact else null` result is reported as an
  unsupported expression. Preserve the native guards, structured scopes and refusal merge.
- **Informational notice.** The source intentionally states the requirement's obligation in
  documentation and provides typed behavior separately in the action and planned case.
  The notice about the lack of an explicit Boolean expression describes that choice.

### 2026-12-06 Audit receipt projection follow-up

The local v0.12.0 build at revision `b95ce7c` reports 15 projection warnings in the
receipt contract and four additional diagnostics in the requirements source. The complete
31-file native gate and the nine-case synthetic receipt assessment passed with zero findings.
All four live SVGs were byte-identical across refresh. The scoped inventory is in
`.tmp/skyview/receipt-refresh-20261206T130623.824734Z/report.json`.

The warning at the comma in each qualified receipt subtype is an additional parser case.
Try this standalone source in SkyView:

```sysml
package ReceiptProjectionExample {
    item def RawSubmission;
    item def EventIdentity {
        attribute eventIdentity : ScalarValues::String;
    }
    item def ReceiptSubmission specializes RawSubmission, EventIdentity;
}
```

In the full model, SkyView skips the comma in both equivalent declarations. Expect both
specialization links and the inherited event identity. Keep both supertype relations in the
native source. The other new findings fit existing constraint/expression, workflow/binding
and library namespace reports (10, 11 and 14). Examples include unresolved
`bind operationIdentity = record.operationIdentity;`, skipped `then` at a guarded succession
and an unresolved `SYSMOD::ExtendedRequirement` reference. The note about the documentation-only
obligation describes its textual form; the separate typed constraint supplies the success predicate.

### 2026-12-06 Reference index timeout in Code view

Opening Code on the refreshed 31-file project in SkyView v0.12.0/`b95ce7c` initially showed
`Reference index unavailable` and `native validation cancelled or timed out: context deadline
exceeded` at 0 of 31 files. The file opened and displayed the updated requirement. The separate
pinned native gate validated all 31 source files with zero findings. Selecting **Retry** restarted
reference indexing. A smaller portable project reproducing the timeout remains unverified.

Check Code indexing with a representative multi-file native project that passes the pinned
validator. Capture the reference index duration and UI deadline independently of projection
diagnostics. The expected outcome is a completed project index with usable navigation or a
specific index failure that preserves the readable source and native validation result.

### Directed material flow regression

SkyView CLI v0.9.0, revision `4e362c6193861f718708cecd30b8d4bfd583b672`, fails to render a saved flow after a valid outer binding whose first feature is a quoted part. This is the existing false-element/endpoint-resolution issue, now confirmed for a directed material flow. The pinned 2026-04 native validator accepted the affected 41-file Homelab model with zero project or library findings. This reproduction does not require the Homelab repo or live project. Live SkyView was not checked for this probe.

Save as `QuotedFlowBindingProbe.sysml`.

```sysml
package QuotedFlowBindingProbe {
    item def Payload;
    port def SendingPort { out item data : Payload; }
    port def ReceivingPort { in item data : Payload; }
    part <'PROBE'> exchange {
        part <'PRODUCER'> producer { port emitter : SendingPort; }
        part <'CONSUMER'> 'Selected issuer' { port recipient : ReceivingPort; }
        flow <'BINARY-FLOW'> binaryFlow from producer.emitter.data to 'Selected issuer'.recipient.data;
        bind 'Selected issuer'.recipient.data = producer.emitter.data;
    }
}
```

Save as `QuotedFlowBindingProbe.views.json`.

```json
{"version":2,"views":[{"id":"projection-probe","title":"Flow projection probe","owner":".","subject":"PROBE","width":690,"height":240,"presentation":true,"nodes":[{"element":"PRODUCER","x":30,"y":70,"width":250,"height":115},{"element":"CONSUMER","x":390,"y":70,"width":250,"height":115}],"edges":[{"element":"BINARY-FLOW","from":"PRODUCER","to":"CONSUMER","points":[[280,129],[390,129]],"label":[335,100]}]}]}
```

```sh
skyview render -in QuotedFlowBindingProbe.sysml -views QuotedFlowBindingProbe.views.json -view projection-probe -out probe.svg
```

**Expected.** the existing typed flow renders from `PRODUCER` to `CONSUMER` with its existing saved route. **Actual.** exit 1, `edge BINARY-FLOW endpoints differ from native model`.

**Control.** delete the outer `bind` and replace the consumer declaration with the equivalent typed port feature value. Re-run the exact same saved view. This control exits 0 and renders the directed native flow.

```sysml
part <'CONSUMER'> 'Selected issuer' {
    port recipient : ReceivingPort {
        in item data : Payload :>> ReceivingPort::data = exchange::producer.emitter.data;
    }
}
```

The affected Homelab selection is `offline-ca-ceremony`, starting at `HL-CA-CEREMONY-INFRASTRUCTURE-CSR`. This is a regression case for the existing issue, not a second issue. A fix should preserve the bound feature and the original directed edge, IDs and saved route when the outer binding remains in the source.

## 12. Documentation can leak to the next sibling

**Attribution / deduplication:** This is documentation ownership in SkyView's partial
parser, distinct from issue 4's ineffective presentation fields and the existing
compartment-visibility controls. The native source and its documentation owners are
correct; the generated card can display another element's documentation.

**Minimal reproduction:** Parse this with the actual pinned `4e362c6` parser, then
compare its element documentation with the official native source index:

```sysml
package DocOwnershipProbe {
    part def First {
        attribute count : ScalarValues::Integer;
        doc /* FIRST owner only */
    }
    part def Second {
        attribute count : ScalarValues::Integer;
        doc /* SECOND owner only */
    }
    part def Third;
}
```

**Expected / actual:** Native ownership is First → FIRST, Second → SECOND, Third →
no documentation. SkyView projects First → empty, Second → FIRST, Third → SECOND.
`parseDoc` stores text in shared `pendingDoc` after an existing member; the next
declaration consumes it, including across a closing owner scope.

The actual configuration view reproduced the consequence: Platform's card showed
Ceph's storage-host documentation, KaaS showed package-level EvaluationCompatibility,
and Ceph showed KaaS's voter-sequence documentation. Native indexing instead gives
each definition its own intended text. The 23-file native gate remains unchanged,
passed with zero findings; this is not a request to move or weaken the model's docs.

**Acceptance:** Associate implicit and explicit documentation with its native owning/
documented element, regardless of preceding members. Preserve multiple/named annotations,
source spans and nested scopes; do not leak text to a later sibling. Cross-check native
owners in regressions for the minimal case and all three actual configuration types.
Card text and properties must agree with the authoritative owner, not a pending-prefix
heuristic.

**Bounded workaround:** Only the newly added configuration entry view is compacted
to omit the incorrectly associated Doc compartments. Native model text stays intact;
Code contains complete vectors/guards. Compact attributes use the renderer's explicit
`+n more` indicator, so this is not a complete parameter listing. Existing three view
definitions and palette remain byte-preserved. This avoids publishing false ownership;
it does not claim that annotation projection has been fixed.

Evidence: `.tmp/skyview/documentation-owner-probe/pinned-parser-docs.json`,
`native-index.json`, `minimal-native-index.json`, and
`project/DocOwnershipProbe.sysml`. The parser fixture ran in an isolated pinned server,
which was terminated; no app source or live model file was changed for the probe.

## 13. Qualify calculations that depend on structural bindings

**Attribution / scope:** This is a verified official-pilot expression-evaluation boundary in the
specific example below. It is not evidence of a SkyView parser defect or a general failure of
every binding form. Static model validation and expression evaluation do not establish structural
instance execution. This finding is separate from issue 11's false binding declarations in the
SkyView projection parser.

**Verified pins:** SkyView v0.9.0, revision `4e362c6193861f718708cecd30b8d4bfd583b672`, executable
SHA256 `b77fdea0ee2c0e8004b8aff37e95608ede655e9c4bbf6d13002c29ca5e5d0ea7`;
unmodified adapter SHA256 `2a7be77fa065e8eadcd495f2d1e0ef1fecbb75a446632de4952242ec42a247ee`.
The adapter delegates to the official 2026-04 pilot, commit
`20897e3122f2c2f8b29389745f0caaaeb7c6e21a`, kernel.jar SHA256
`7d6f1f2d555ddde2538a2b4f726709ba261567aa6c7eb172ad7db762d01efbaf`.
The standards-lock SHA256 is `045e140dae7f5fc36939818a8e581fd7a4f4f7ae32d9c109586fc5f441942564`.

**Minimal reproduction:** Save this as `StructuralBindingProbe.sysml`. It is formatted equivalently
to the retained single-line input; it declares no running system or measured state.

```sysml
package StructuralBindingProbe {
    private import ScalarValues::*;
    part def Child { attribute count : Integer; }
    part def Parent {
        attribute count : Integer;
        part child : Child;
        bind child.count = count;
    }
    part selected : Parent { attribute :>> count = 3; }
    calc def Assess {
        return : Integer =
            (if selected.count == 3 ? 1 else 0) +
            (if selected.child.count == selected.count ? 2 else 0);
    }
}
```

Use the exact adapter and verified standards bundle above, exposed through
`SKYVIEW_NATIVE_ADAPTER` and `SKYVIEW_SYSML_HOME`. Generate the request and invoke the adapter:

```sh
python3 - <<'PY' > request.json
import json
from pathlib import Path
print(json.dumps({
    "files": {"StructuralBindingProbe.sysml": Path("StructuralBindingProbe.sysml").read_text()},
    "calculation": {
        "file": "StructuralBindingProbe.sysml",
        "name": "StructuralBindingProbe::Assess",
        "arguments": []
    }
}))
PY
java -Xmx1g -Dfile.encoding=UTF-8 '-Djdk.serialFilter=!*' \
  -cp "$SKYVIEW_SYSML_HOME/kernel.jar" "$SKYVIEW_NATIVE_ADAPTER" \
  "$SKYVIEW_SYSML_HOME/sysml.library" < request.json
```

**Expected qualification / actual:** Actual response is
`{"diagnostics":[],"filesChecked":1,"value":1}`. The direct selected feature-value equality is
true, while the declared structural-binding equality is false. If this invocation executed the
structural equation, both bits would be true and the result would be `3`. This probe does not
establish that structural instance execution is part of the pilot expression evaluator's contract.
The product should expose that boundary so the result cannot be read as proof that the declared
binding was executed or violated. Full binding propagation is a separate capability decision
requiring upstream qualification; do not relabel the observed false result as a pass.

**Acceptance:** Retain the source and direct-value control. Identify unsupported structural
dependencies or document the bounded evaluation semantics. Do not suppress a false result,
weaken the model's binding, or infer structural execution from static validity. Qualify additional
binding forms separately before generalizing the capability.

**Current bounded workaround:** Homelab's selected predicates read actual selected native parameter
values. The official AST separately verifies the declared host-count `BindingConnector` ends and
rejects conflicting explicit selected overrides. The report calls this declaration inspection,
not structural instance execution. Unknown worker/OSD inputs remain pending. No SkyView app/source
update was made for this probe or workaround.

Evidence: `.tmp/selected-configuration/native-binding-reproducer/` contains
`StructuralBindingProbe.sysml`, `request.json`, `native-result.json`, `report.json` and `stderr.log`.
Exact retained native source SHA256:
`325005beed36ed30e2e74f5df84b72687de11eef941625cd66a42bda7ddd0124`.

## 14. Concerns, framing and library namespaces are not faithfully projected

**Attribution / deduplication:** These are two independently reproduced native-syntax/namespace
limits in SkyView's partial parser. They are separate from issue 2's view selectors over sibling
files: the minimal failures below occur within individual files. They are not native validation
failures, a general use-case-language failure, or the official evaluator boundary in issue 13.

**Verified pins:** The unchanged v0.9.0 CLI is revision
`4e362c6193861f718708cecd30b8d4bfd583b672`, executable SHA256
`b77fdea0ee2c0e8004b8aff37e95608ede655e9c4bbf6d13002c29ca5e5d0ea7`.
Native checking uses the official 2026-04 bundle, standards-lock SHA256
`045e140dae7f5fc36939818a8e581fd7a4f4f7ae32d9c109586fc5f441942564`, adapter SHA256
`2a7be77fa065e8eadcd495f2d1e0ef1fecbb75a446632de4952242ec42a247ee`, and kernel.jar SHA256
`7d6f1f2d555ddde2538a2b4f726709ba261567aa6c7eb172ad7db762d01efbaf`.

Save these three native files together in a scratch directory named `probe`.

`LibraryPackageProbe.sysml`:

```sysml
library package ProbeLibrary {
    part def Contract;
}
package LibraryConsumer {
    part service : ProbeLibrary::Contract;
}
```

`PlainPackageControl.sysml`:

```sysml
package PlainLibrary {
    part def Contract;
}
package PlainConsumer {
    part service : PlainLibrary::Contract;
    use case def Task;
    use case exerciseCase : Task;
}
```

`ConcernFrameProbe.sysml`:

```sysml
package ConcernFrameProbe {
    part def Service;
    part service : Service;
    concern def Objective;
    concern <'CF-CONCERN'> purpose : Objective {
        subject system : Service = service;
    }
    requirement <'CF-REQ'> guardrail {
        subject system : Service = service;
        frame ConcernFrameProbe::purpose;
        require constraint { true }
    }
    dependency <'CF-COVERAGE'> from purpose to guardrail;
}
```

Run the actual native and projection tools with the verified installation:

```sh
"$SKYVIEW_BIN" lint -project-dir probe -toolchain "$SKYVIEW_SYSML_HOME" -report native.json
"$SKYVIEW_BIN" inspect -in probe/LibraryPackageProbe.sysml
"$SKYVIEW_BIN" inspect -in probe/PlainPackageControl.sysml
"$SKYVIEW_BIN" inspect -in probe/ConcernFrameProbe.sysml
```

**Native result:** All three files passed together with zero project/library diagnostics; native
source SHA256 `fd25a5fa0bdb8743213804f8323f1e3440822cea97b4c405d8733c07f3e5d3dd`.
An earlier scratch attempt used the reserved control name `perform`; that failed fixture is retained
separately and is not counted as a pass. The corrected control is the `exerciseCase` source above.

**Projection result A — library namespace:** Inspection exits zero but reports
`Skipping unexpected "ProbeLibrary" in declaration`, element ID `package`, followed by
`Unresolved type 'ProbeLibrary::Contract'`. The ordinary-package control, including its typed
use case, has zero projection diagnostics. The `library package` prefix therefore has a confirmed
namespace-projection gap; this reproduction does not involve a missing sibling source.

**Projection result B — concern/framing:** Inspection explicitly marks both `concern` declarations
as not projected. It reports `Skipping unexpected "::" in declaration` at the framing clause
(element ID `ConcernFrameProbe::guardrail::ConcernFrameProbe`) and
`Unresolved dependency source 'purpose'`. The native concern and framing relationship must remain
intact; replacing the concern with a part or the framing with an ordinary dependency would change
the engineering semantics.

**Actual Homelab consequence:** `HomelabConcept` acquires five unresolved dependency-source warnings
for its native `operationalObjectives`; qualified `frame HomelabConcept::operationalNeeds` clauses
also produce skipped-`::` warnings. The vendored SYSMOD files begin with `library package SYSMOD`
and `library package ISO15288Processes`; the partial project reports skipped namespace names and
unresolved `SYSMOD::Project`, `SYSMOD::ExtendedRequirement` and `SYSMOD::SystemUseCase` types.
The tiny namespace control proves one mechanism, not that fixing that prefix alone qualifies every
SYSMOD construct. Unquoted workflow bindings belong to issue 11; ordered/assertion warnings belong
to issue 10. Do not file each dependent unresolved library type as a separate use-case defect.

**Acceptance:** Preserve library-package namespace identity and resolve its same-file and project
types. Represent native concern definitions/usages, subjects/stakeholders and qualified framing
references without fabricated declarations; retain the concern's identity as a relationship endpoint.
Add the plain-package/use-case control and both minimal failures as regressions. Until supported,
report projection coverage explicitly and keep native validation authoritative. Do not delete valid
concerns, fields, library modifiers or frames to reduce warning counts.

Evidence: `.tmp/selected-configuration/language-projection-probe/` contains the exact three sources,
`native-validation.json`, native log, each CLI projection JSON/stderr and the combined `report.json`.
The invalid first fixture remains in `attempt-1-invalid-control-name/`. No application, production
model, saved view or palette was changed for these probes.

## 15. Explicit flow payload types are not projected

Pinned SkyView v0.9.0, revision `4e362c6193861f718708cecd30b8d4bfd583b672`, drops a flow with `of Payload` while retaining the same direct binary flow when the payload type is declared on both endpoints. The installed v0.13.0 source at `8384bfc` has the same `parseFlow` restriction. Live v0.13 was not exercised in this reproduction.

Save `TypedFlowProbe.sysml`:

```sysml
package TypedFlowProbe {
    item def Payload;
    port def SendingPort { out item data : Payload; }
    port def ReceivingPort { in item data : Payload; }
    part <'PROBE'> exchange {
        part <'PRODUCER'> producer { port emitter : SendingPort; }
        part <'CONSUMER'> consumer { port recipient : ReceivingPort; }
        flow <'TYPED-FLOW'> typedFlow of Payload from producer.emitter.data to consumer.recipient.data;
        flow <'BINARY-FLOW'> binaryFlow from producer.emitter.data to consumer.recipient.data;
    }
}
```

Save `TypedFlowProbe.views.json`:

```json
{"version":2,"views":[{"id":"projection-probe","title":"Typed flow projection probe","owner":".","subject":"PROBE","width":690,"height":240,"presentation":true,"nodes":[{"element":"PRODUCER","x":30,"y":70,"width":250,"height":115},{"element":"CONSUMER","x":390,"y":70,"width":250,"height":115}],"edges":[{"element":"TYPED-FLOW","from":"PRODUCER","to":"CONSUMER","points":[[280,129],[390,129]],"label":[335,100]}]}]}
```

Run `skyview inspect -in TypedFlowProbe.sysml` and `skyview render -in TypedFlowProbe.sysml -views TypedFlowProbe.views.json -view projection-probe -out typed-flow.svg`. `inspect` reports line 8 as unsupported with `only binary from/to flows are projected`. Rendering fails with `model identity "TYPED-FLOW" not found`. Change just the selection key `TYPED-FLOW` to `BINARY-FLOW` and render to `binary-flow.svg`. The control renders the directed native relationship between the same two typed endpoints.

The official 2026-04 native runner reported no diagnostic on this probe.

**Expected**. Both native directed relationships are selectable. The explicitly typed relationship retains its exact payload type, endpoints, direction and stable ID in the view and export. Keep the untyped control as a regression.

**Dedup check**. The Homelab handover already has separate inherited-port and complete-project export findings under item 5 as well as action/expression and allocation findings. This single-file minimal unsupported production isolates explicit flow payload projection, which was absent from those entries. The offline ceremony uses the native binary form with the identical typed port-item endpoints while this is open.

## Figure adoption handover

### Qualified type labels disappear in narrow SVG nodes

In SkyView v0.9.0 (`4e362c6`), using the portable `skyview render` command, a bound `ref part` with a long package-qualified type displays a bare colon in a 185 × 60 node. The same native bind with a scoped import displays `: StateService`. Track this with SVG node text fitting or qualifier handling if already reported. I verified the portable CLI; live-workbench impact has yet to be verified.

Save these two model files alongside the selection JSON.

`Domain.sysml`
```sysml
package PlatformArchitectureProviderModel { part def StateService; part directory : StateService; }
```

`Deployment.sysml`
```sysml
package Deployment { part <'EXAMPLE'> DeploymentTopology {
        ref part <'DIR-REF'> 'Database'
            : PlatformArchitectureProviderModel::StateService = PlatformArchitectureProviderModel::directory { port service; }
    }
}

```

`Type.views.json`
```json
{
  "version": 2,
  "views": [
    {
      "id": "type-label",
      "title": "Qualified type label",
      "owner": ".",
      "subject": "EXAMPLE",
      "presentation": true,
      "width": 370,
      "height": 120,
      "nodes": [
        {
          "element": "DIR-REF",
          "x": 18,
          "y": 20,
          "width": 185,
          "height": 60
        }
      ],
      "edges": []
    }
  ]
}
```

```sh
skyview render -in Deployment.sysml -views Type.views.json -view type-label -out Type.svg
```

Inspect the Database node's type line. Actual: only `:` is written into the SVG. Expected: a useful qualified-name elision, wrapped label, or short type name with the full name available. Expanding the card or importing the type within the Deployment package preserves semantics and can work around the defect. The same saved diagram and bound native part should work with either SysML spelling.

### Periods inside quoted flow endpoint names

The Homelab-pinned SkyView CLI fails to render a saved, explicitly directed typed flow when one part name is a quoted unrestricted name containing a period. This occurred on the model representation of a systemd timer. We retained the exact unit name in its SysML documentation and used a display alias without the period. The runtime design and flow type are unchanged.

**Reproduction**

Save as `QuotedFlow.sysml`.

```sysml
package QuotedFlow {
    item def Heartbeat;
    port def HeartbeatOutput { out item value : Heartbeat; }
    port def HeartbeatInput { in item value : Heartbeat; }
    part <'CASE'> Detector {
        part <'TIMER'> 'health.timer' { port outbox : HeartbeatOutput; }
        part <'OBSERVER'> Observer { port inbox : HeartbeatInput; }
        flow <'PULSE'> 'Heartbeat sent'
            from 'health.timer'.outbox.value to Observer.inbox.value;
    }
}
```

Save as `QuotedFlow.views.json`.

```json
{
  "version": 2,
  "views": [
    {
      "id": "quoted-flow",
      "title": "Quoted flow",
      "owner": ".",
      "subject": "CASE",
      "presentation": true,
      "width": 740,
      "height": 262,
      "nodes": [
        {
          "element": "TIMER",
          "x": 35,
          "y": 110,
          "width": 200,
          "height": 100
        },
        {
          "element": "OBSERVER",
          "x": 480,
          "y": 110,
          "width": 200,
          "height": 100
        }
      ],
      "edges": [
        {
          "element": "PULSE",
          "from": "TIMER",
          "to": "OBSERVER",
          "points": [
            [
              235,
              160
            ],
            [
              480,
              160
            ]
          ],
          "label": [
            350,
            136
          ]
        }
      ]
    }
  ]
}
```

Run:

```sh
skyview render -in QuotedFlow.sysml -views QuotedFlow.views.json -view quoted-flow -out QuotedFlow.svg
```

The SysML Pilot 2026-04 native validator accepts the fixture with zero model or library diagnostics. The Homelab-pinned SkyView renderer exits 1 and reports `edge PULSE endpoints differ from native model`. As a control, replace both occurrences of `'health.timer'` with `'health timer'`, leave the view IDs and route unchanged, and render to a fresh output path. The control exits 0 and produces the SVG.

**Expected**

Honor the quoted name as one segment and resolve the real TIMER owner, skipping only the separators outside the quoted name. The matching saved edge should render with the typed flow and retain its original source name and geometry. Test the rename-free fixture in parser/projection, saved-view renderer and SVG export. Also verify that genuinely detached endpoints still fail.

**Existing scope**

This is concrete downstream evidence for the existing `QuotedFlowBindingProbe.sysml` track in the v0.14 backlog. Cross-reference [#95 for graphical flow coverage](https://github.com/Rexus/SkyView/issues/95) and [#106 for qualified projection and quoted segments](https://github.com/Rexus/SkyView/issues/106). The scope of [#127](https://github.com/Rexus/SkyView/issues/127) is outer binding relationships. This reproducer uses an ordinary typed item flow and one file. No need to reopen a closed issue without checking the official release and current development build.

Reproduced with the CLI pinned by Homelab. Current live application and official release comparisons remain open.

### Route a native feature-chain connector to its selected nested part

**Reproduced:** SkyView v0.13.0 (`8384bfcdf27756af7f285c1143a7efdf57e1aa6f`) offline renderer. The model uses a native connector to a port of an explicitly owned subpart. Selecting the subpart as the diagram endpoint rejects the view because the renderer anchors the connector at the first part in the feature chain. Track the endpoint projection separately and cross-reference [#118](https://github.com/Rexus/SkyView/issues/118) for selection identity and [#106](https://github.com/Rexus/SkyView/issues/106) for qualified resolution. Those closed issues do not specify direct drawing from the selected nested port.

Save `nested-endpoint.sysml`:

```sysml
package NestedEndpoint {
    port def Link;
    part <'ROOT'> root {
        part <'SHELL'> shell {
            part <'LEAF'> leaf { port p : Link; }
        }
        part <'RECEIVER'> receiver { port p : Link; }
        connection <'WIRE'> wire connect shell.leaf.p to receiver.p;
    }
}
```

Save `nested-endpoint.views.json`:

```json
{
  "version": 2,
  "views": [
    {
      "id": "nested-port", "title": "Nested port attachment", "owner": ".",
      "subject": "ROOT", "presentation": true, "width": 640, "height": 240,
      "nodes": [
        {"element": "LEAF", "x": 35, "y": 70, "width": 185, "height": 100},
        {"element": "RECEIVER", "x": 415, "y": 70, "width": 185, "height": 100}
      ],
      "edges": [
        {"element": "WIRE", "from": "LEAF", "to": "RECEIVER",
         "points": [[220, 120], [415, 120]], "label": [318, 100]}
      ]
    }
  ]
}
```

Run:

```bash
skyview render -in nested-endpoint.sysml -views nested-endpoint.views.json -view nested-port -out nested-endpoint.svg
```

**Actual:** `edge WIRE endpoints differ from native model`. Choosing the ancestor `SHELL` as the route node can render the semantic relationship as a summarized outer boundary. The spelling `shell::leaf.p` also renders, but replacing the dotted feature chain with that spelling is rejected when the official SysML Pilot checks featuring types in the project.

**Expected:** A focused view may route `WIRE` directly to the selected `LEAF.p`. An overview may still route the relationship from `SHELL` when the selected leaf is hidden. Preserve relation IDs and the underlying feature chain in both projections.

**Homelab effect:** The cache guest view shows a native VirtIO NIC and an explicit connection to External edge, but the official renderer starts the line at the VM frame. The label retains the native NIC path. This preserves semantics while the nested-port projection is improved.

### Follow a part to its curated view in another file

**Add to [#77, Semantic model refactoring and engineering navigation](https://github.com/Rexus/SkyView/issues/77).**
Coordinate the view-selection aspect with [#51](https://github.com/Rexus/SkyView/issues/51).
[#118](https://github.com/Rexus/SkyView/issues/118) is the prerequisite for resolving contextual
and cross-file identities in a saved view. This report concerns opening a saved view as a destination.

**Observed on the shared development workbench, which displays v0.13.0 Unofficial.** In a
repo-root project, double-clicking Software Intake in System Overall opened the correct usage under
`HomelabLogicalArchitecture.sysml` in the automatic Model diagram. The saved logical Intake view lives
with the reusable Intake type in a different file and was absent from the opened file's diagram picker.
The saved overview itself remains correctly compact.

**Standalone reproduction.** Create these files in one disposable project.

```sysml
package SupplyDesign {
    part def <'DEMO-SUPPLY-TYPE'> SupplyService {
        part <'DEMO-PROXY'> proxy;
        part <'DEMO-CACHE'> cache;
    }
}
```

```sysml
package SystemDesign {
    part def <'DEMO-SYSTEM'> System {
        part <'DEMO-SUPPLY'> supply : SupplyDesign::SupplyService;
    }
}
```

1. In `SystemDesign.sysml`, save an overview whose subject is `DEMO-SYSTEM` and show only the
   `DEMO-SUPPLY` card. In `SupplyDesign.sysml`, save a detail view whose subject is `DEMO-SUPPLY-TYPE`
   and show proxy and cache. Keep each file's saved view under its existing owner.
2. From the saved overview, open the supply card's detail. Observe the active file, scope and
   diagram ID. Check whether the focused saved view can be selected without finding the other file
   in the tree. Include the common case of an intermediate specialization between usage and type.
3. Expect the UI to offer the relevant cross-file curated view as a distinct destination, with
   an intentional choice among multiple matches. Preserve the automatic view as another option.
   Keep the usage, type and declared file identifiable, and preserve the route through a project
   ZIP round trip. Opening a destination should leave both layouts and the native model unchanged.

**Current Homelab route.** The repo follow-through map names the owning file and exact saved view.
The overview shows the same usage while its internal roles remain in the focused model.

### Diagrams that require additional renderer support

Shared-view export was checked with official SkyView v0.13.0 at revision
8384bfcdf27756af7f285c1143a7efdf57e1aa6f and the v0.14 review development build
at revision a75b57da42e3a0740eaf8682a665c07d8874cc8c with a modified source state.
Both builds exported model-backed structural views and native linear action flows.

#### Native sequence diagrams for SysML interaction semantics

This is a sequence projection request. The
[public roadmap](https://github.com/Rexus/SkyView/blob/v0.13.0/docs/viewer-design.md#sequence-diagrams)
lists sequence diagrams as planned. The closed
[issue #113](https://github.com/Rexus/SkyView/issues/113) covers the related
linear action-flow feature.

Save this as MessageProbe.sysml in an empty scratch project.

~~~sysml
package MessageProbe {
    item def Payload;
    occurrence exchange {
        part client {
            event occurrence requestSent;
            then event occurrence replyReceived;
        }
        part provider {
            event occurrence requestReceived;
            then event occurrence replySent;
        }
        message submit of Payload from client.requestSent to provider.requestReceived;
        message acknowledge of Payload from provider.replySent to client.replyReceived;
        succession order first submit then acknowledge;
    }
}
~~~

Save this as messages.views.json.

~~~json
{
  "version": 2,
  "views": [
    {
      "id": "probe",
      "title": "Native messages",
      "owner": ".",
      "subject": "MessageProbe::exchange",
      "presentation": true,
      "width": 608,
      "height": 300,
      "nodes": [
        {"element": "MessageProbe::exchange::client::requestSent", "x": 52, "y": 85, "width": 148, "height": 52},
        {"element": "MessageProbe::exchange::provider::requestReceived", "x": 400, "y": 85, "width": 148, "height": 52},
        {"element": "MessageProbe::exchange::provider::replySent", "x": 400, "y": 195, "width": 148, "height": 52},
        {"element": "MessageProbe::exchange::client::replyReceived", "x": 52, "y": 195, "width": 148, "height": 52}
      ],
      "edges": [
        {"element": "MessageProbe::exchange::submit", "from": "MessageProbe::exchange::client::requestSent", "to": "MessageProbe::exchange::provider::requestReceived", "points": [[200,111],[400,111]], "label": [295,101]},
        {"element": "MessageProbe::exchange::acknowledge", "from": "MessageProbe::exchange::provider::replySent", "to": "MessageProbe::exchange::client::replyReceived", "points": [[400,221],[200,221]], "label": [295,211]}
      ]
    }
  ]
}
~~~

~~~sh
standards="$(mktemp -d)"
skyview standards-setup -toolchain "$standards"
skyview lint -project-dir . -toolchain "$standards"
skyview render -in MessageProbe.sysml -views messages.views.json -view probe -out probe.svg
~~~

The native checker passes. Shared-view export reports
`node kind "event occurrence" not supported by presentation renderer`.
Adding `"projection":"sequence"` to the view reports `invalid projection for view probe`.
Expected editor and offline SVG support for participant lifelines, the ordered event
occurrences attached to them, and directed message labels. Add guard/alternative/loop
regions where those exist in the source model, preserve harmless layout edits, and
keep the SVG's element IDs traceable to those in the native model.

#### Branching, merges and concurrent paths in native action-flow shared views

Extend [issue #113](https://github.com/Rexus/SkyView/issues/113) with a follow-up.
The [Shared Presentation documentation](https://github.com/Rexus/SkyView/blob/v0.13.0/docs/shared-presentation.md)
defines the first projection as a linear chain. Start with its documented example.
Add a native decision and two guarded outgoing successions, merge the paths and
then terminate. Run the same documented offline render with `"projection":"action-flow"`.
Expected model-connected decision, guard labels and merge. Add fork, join, and
loop-back cases separately so the preview and offline export agree without
flattening deployment or recovery alternatives.

#### Model-backed quantitative charts in shared views

The upstream public issue search returned no specific quantitative plot projection.
[Issue #81](https://github.com/Rexus/SkyView/issues/81) covers calculations and is
related to sourcing values.

Create a SysML package and part definition with two literal Real attributes.
Start with a saved structural or action-flow JSON view, set its subject to the part,
and put `"projection":"xy-chart"` on the view. Run the same offline render as above.
The supported projection choices both render their own views, while the proposed
chart projection reports `invalid projection for view probe`. Expected plot support
for SysML study or result values, axis units and scale, categorical labels or series
legend, and export with model element IDs. The editor and offline SVG should use
the same binding, with no second set of typed-in measurements.

## What already works

Native node dragging, connector segment and attachment movement, label dragging and
keyboard adjustments, saved layout, and boundary labels are already supported. Do not
file them as absent. The existing node-resizing and compartment-visibility reports
remain separate; this handover does not duplicate them. No backlog message was sent.
