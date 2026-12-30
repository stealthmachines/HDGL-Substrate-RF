# Canonical boundaries — proposed reading rules

**Status: PROPOSED / NONCANONICAL. This document does not amend or define the code.**

## Source hierarchy

When documentation and implementation disagree, use this order for investigation:

1. Executable source at the exact revision.
2. Build files, build flags, and packaged artifacts at that revision.
3. Explicit test output, with the environment and tested configuration identified.
4. Checked-in documentation, reconciled against the above.
5. Historical notes, observations, interpretations, and proposals.

This is a review method, not a claim that every source path or build configuration has already been audited.

## Evidence labels

| Label | Meaning |
|---|---|
| Source-defined | Relevant code is present at the inspected revision. |
| Help-advertised | Help text prints or lists the feature. |
| Runtime-recognized | A parser or dispatcher accepts the token. |
| Build-included | The relevant source is included by the named build configuration. |
| Build-verified | A recorded build completed. |
| QEMU-tested | A named test exercised the behavior in QEMU. |
| Hardware-tested | A named physical machine exercised the behavior. |
| Release-identified | The release artifact and identity are recorded. |
| Historical | The claim belongs to another revision, date, or test context. |
| Proposed | Described as future or intended work. |
| Not established | The available evidence does not establish the claim. |

These labels are deliberately non-equivalent. Source presence does not prove inclusion in a binary. Inclusion does not prove correct execution. QEMU success does not prove physical hardware operation.

## Claim format

For every material claim, eventually record:
- exact branch and commit;
- exact source path and relevant symbol/handler;
- relevant build guard and build command;
- artifact identity where applicable;
- test command, environment, and observed result;
- limits and untested cases.

## Interpretation firewall

Do not promote analogy, architectural interpretation, inferred behavior, or roadmap language into statements of current implementation. Preserve source terminology where possible. If the code does not establish a proposition, say so plainly.
