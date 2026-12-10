# SYSMOD Percentage compatibility correction

Applies to SYSMOD release 5.1.8, commit `8f31218785be3cab5097e74742d1aaf849f1e2aa`.
This is a disclosed Homelab modification of the Apache-2.0 core library, dated 2026-12-05.
The original license and copyright remain intact; a change notice is included in the modified file.

## Diagnosis and change

The pinned native validator rejects the upstream core's `Percentage` attribute definition and the
`StepStatus.percentage` attribute usage. The reported rules are `validateAttributeDefinitionFeatures`
and `validateAttributeUsageFeatures`: an attribute's features must be non-composite. The cause is the
unnamed composite asserted constraint inside `Percentage`; the second error inherits that feature.

The [stored patch](PercentageReferentialConstraint.patch) adds `ref` before that `assert constraint`,
making its usage referential. The assertion remains asserted and retains exactly the expression
`that >= 0.0 and that <= 1.0`. No bound, default, requirement, parser rule or diagnostic is removed.
The only other change is the source-header modification notice.

The correction follows the non-composite attribute feature rules in SysML 2.0 §§8.3.7.2–8.3.7.3.
The `AssertConstraintUsage` grammar accepts an occurrence-usage prefix, including `ref`; this preserves
the constraint's asserted Boolean meaning while correcting its feature composition. [1][2]

## Provenance and verification

The [source lock](source.json) retains separate upstream and patched hashes. Its ordinary local
`sha256` verifies the actual patched file consumed by validation and rendering. The process-reference
dependency and Apache license are unchanged.

The patch's reverse-application check passed, and reconstructing the original source reproduces
upstream Git blob `74e1a143686fcbe4343831422a2b77246a28b522`. The complete affected project and imports
must still pass the normal native gate before any publication. A successful patch application alone
does not establish model validity or operational verification.

Review this correction when updating SYSMOD or the pinned language/tool baseline. Prefer retiring it
when an upstream release supplies the correct referential assertion. Do not silently drop the numeric
constraint or suppress the validator merely to accept an upstream release.

## References

1. [OMG SysML 2.0 language specification, formal/2026-03-02](https://www.omg.org/spec/SysML/2.0/Language/PDF),
   §§8.3.7.2–8.3.7.3, 8.2.2.20 and 7.20.3.
2. [Official pilot implementation grammar](https://github.com/Systems-Modeling/SysML-v2-Pilot-Implementation/blob/20897e3122f2c2f8b29389745f0caaaeb7c6e21a/org.omg.sysml.xtext/src/org/omg/sysml/xtext/SysML.xtext),
   `AssertConstraintUsage`, `OccurrenceUsagePrefix` and `BasicUsagePrefix`.
