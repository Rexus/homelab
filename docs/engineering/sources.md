# Verified engineering sources

Checked **2026-12-05**. These sources identify adopted references and support the bounded alignment
claims in the [engineering method](methodology.md). They do not prove a running deployment, model
correctness, standards conformance or an architect's certification.

## Contents

- [Dependency provenance](#dependency-provenance)
- [Reference register](#reference-register)
- [Use and review](#use-and-review)

## Dependency provenance

SYSMOD's mutable website and `main` branch can describe later work. The adopted release is pinned to
an immutable commit, rather than to whatever the website currently displays.

| Field | Verified value |
| --- | --- |
| Repository | `MBSE4U/sysmod-sysmlv2` |
| Release/tag | `5.1.8`, published 2026-10-31 20:30:02 UTC [1] |
| Commit | `8f31218785be3cab5097e74742d1aaf849f1e2aa` [1] |
| Imported scope | Core `SYSMOD.sysml` including nested `SYSMODProcesses`, plus required `SYSMOD15288.sysml` supplying `ISO15288Processes` [2] |
| Upstream core Git blob | `74e1a143686fcbe4343831422a2b77246a28b522` |
| Upstream core SHA-256 | `1c6160d24424be63d4bd1624da1d2f37bd91e74c99c4639a89fbcc7bac5ca907` |
| Local patched core Git blob | `6d99c22fa4778b9bc97504e6a686231199378798` |
| Local patched core SHA-256 | `e01cf9c1a9dda8386b231b4293a15a3c4344c324e1b8b7a039efb08b9e04cedd` |
| Compatibility change | [Referential Percentage bounds assertion](../../third-party/sysmod/Compatibility.md); same numeric bounds and assertion, no validator waiver |
| Process-reference Git blob | `c12970252dc65437302c814713f095c858980f62` |
| Process-reference SHA-256 | `32f9309460a91cc4c9a4ddeca3765e59c32a67d8c3a44a350e86481fdff77329` |
| Header caveat | Core file says `Version v5.1.7` within release 5.1.8; retained unchanged |
| License | Apache License 2.0, copyright 2026 MBSE4U, Tim Weilkiens [2][5] |
| License Git blob | `261eeb9e9f8b2b4b0d119366dda99c6fd7d35c64` |
| License SHA-256 | `c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4` |
| NOTICE | No upstream root `NOTICE` at the pinned commit; [local attribution](../../third-party/sysmod/NOTICE.md) does not replace the license |
| Local lock | [source.json](../../third-party/sysmod/source.json) |

The upstream sources and license were fetched from the GitHub contents API at the pinned commit.
Their bytes were checked against the returned Git blob IDs before the disclosed core compatibility
patch. The process-reference file and license remain unchanged. Both sources intentionally retain no
final newline, matching upstream. Keep dependency updates separate from ordinary Homelab design changes.

## Reference register

1. **SYSMOD release identity.** [Release 5.1.8](https://github.com/MBSE4U/sysmod-sysmlv2/releases/tag/5.1.8)
   and [tag reference](https://api.github.com/repos/MBSE4U/sysmod-sysmlv2/git/ref/tags/5.1.8).
   The tag resolves to the commit recorded above. The release is published, not a prerelease.
2. **SYSMOD core concepts.** [Pinned SYSMOD.sysml](https://github.com/MBSE4U/sysmod-sysmlv2/blob/8f31218785be3cab5097e74742d1aaf849f1e2aa/SYSMOD.sysml).
   The actual definitions establish project/context chains, concerns, stakeholders, requirements,
   use cases, architecture allocations and verification context. The required
   [SYSMOD15288.sysml](https://github.com/MBSE4U/sysmod-sysmlv2/blob/8f31218785be3cab5097e74742d1aaf849f1e2aa/SYSMOD15288.sysml)
   supplies the core's `ISO15288Processes` refinement targets and carries the same Apache-2.0 header.
   These sources are authoritative for
   library spelling and available features; the library's documentation is not project execution evidence.
3. **SysML language.** [OMG SysML 2.0 specification](https://www.omg.org/spec/SysML/2.0/About-SysML).
   Formal adoption: September 2025; language PDF listed as `formal/26-03-02`.
   Local parser/standard-library qualification is tracked independently.
4. **Underlying semantic language.** [OMG KerML 1.0 specification](https://www.omg.org/spec/KerML/1.0/About-KerML).
   Formal adoption: September 2025; specification PDF listed as `formal/26-03-01`.
5. **SYSMOD license.** [Pinned Apache-2.0 LICENSE](https://github.com/MBSE4U/sysmod-sysmlv2/blob/8f31218785be3cab5097e74742d1aaf849f1e2aa/LICENSE).
   The vendored copy preserves its terms and source notices. This permissive dependency license does
   not relicense Homelab or grant rights to the separately published methodology books.
6. **AgileML inspiration boundary.** [Creator's AgileML description](https://agileml.com/).
   It describes a lean UML/SysML profile and recursive analysis/design patterns. It is a distinct
   approach, not the SysML v2 language or an ISO standard; Homelab does not claim that profile.
7. **Lifecycle process framework.** [ISO/IEC/IEEE 15288:2023](https://www.iso.org/standard/81702.html).
   Edition 2, published May 2023, stage 60.60. The publisher explicitly permits iterative, concurrent
   and recursive application and does not prescribe a particular lifecycle model or methodology.
8. **Model-based engineering methods/tools.** [ISO/IEC/IEEE 24641:2023](https://www.iso.org/standard/79111.html)
   and [IEEE status](https://standards.ieee.org/ieee/24641/10139/).
   Edition 1, published May 2023, stage 60.60/active. It addresses model-based engineering activities,
   methods and tool capabilities; it does not add another system lifecycle.
9. **Systems engineering agility.** [ISO/IEC/IEEE 24748-10:2026](https://www.iso.org/standard/90086.html).
   Edition 1, published February 2026 (publication stage reached 2026-02-17), stage 60.60.
   Guidance for selecting and applying strategic aspects of systems engineering agility in a
   15288 process context. Older references calling it a draft are obsolete.
10. **Architecture description.** [ISO/IEC/IEEE 42010:2022](https://www.iso.org/standard/74393.html).
    Edition 2, published November 2022, stage 60.60. It concerns architecture descriptions,
    viewpoints, model kinds and their relationships, rather than prescribing an architecting method.
11. **Requirements engineering.** [ISO/IEC/IEEE 29148:2018](https://www.iso.org/standard/72089.html).
    Edition 2, published November 2018; confirmed in 2024 and still current, with stage 90.92
    (to be revised) and a DIS successor under development. The draft is not adopted here.

## Use and review

Use standard titles/editions and primary-source links without reproducing copyrighted standards.
The foundation's alignment claims are limited to public scope/status information and the recorded
project practices. A future conformance claim requires access to the full applicable texts, explicit
tailoring, an assessment scope and evidence against the actual provisions.

For project facts, record the source path and revision, the extracted statement, its status and any
conflict or unknown. Distinguish user-accepted intent, source-observed implementation, legacy claims
and runtime evidence. Preserve useful legacy decisions only with provenance; carry unverified claims
as questions rather than promoting them to requirements.

Recheck editions/status when changing this profile, updating the dependency or proposing conformance.
For a dependency update, review the release diff, licensing and imports; replace the pinned upstream
inputs; re-evaluate or retire the explicit compatibility patch; update notices and hashes; validate the complete model and imports; then regenerate affected
views. Do not silently track `main`, overwrite notices, or change requirement meaning to accommodate a
parser regression.
