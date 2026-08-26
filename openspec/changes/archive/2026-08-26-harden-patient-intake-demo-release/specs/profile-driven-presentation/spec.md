# Delta Spec: profile-driven-presentation

## ADDED Requirements

### Requirement: The neutral client hardcodes no domain identity
This repository MUST NOT hardcode a domain persona id, persona display name,
wordmark, or domain-specific application title on any surface — production
entrypoint, harness entrypoint, shell, widget, or demo scaffolding. Domain
identity MUST reach any rendered surface only as data resolved from a profile
bundle (or, once branding lands, a branding overlay), so the "pin and profile,
never fork" doctrine holds in code and not only in prose.

#### Scenario: Demo identity comes from a bundle
- **WHEN** the demo renders a domain persona and display name
- **THEN** those values are resolved from a profile bundle's persona catalog
  through the existing profile provider seam, not from a constant declared in this
  repository's source

#### Scenario: Neutral defaults with no bundle
- **WHEN** any entrypoint runs with no profile bundle present
- **THEN** it renders exactly today's neutral defaults, inventing no persona and
  no domain title

#### Scenario: Domain wording removed rather than relocated
- **WHEN** a domain name, persona label, or product title would otherwise be
  written into this repository's code
- **THEN** it is expressed as bundle data instead, and the code carries only the
  neutral seam that reads it

### Requirement: The harness demo uses the production profile seam
The `XF_LAB` harness MUST seed its persona and presentation through the same
profile provider seam the production entrypoint uses, rather than a parallel path,
so a walkthrough of the harness is real evidence for the profile-consumption path.
The harness demo bundle MUST remain lab-only: the production entrypoint MUST NOT
reference it, and the production build MUST stay bundle-free (naked) by default.

#### Scenario: Harness seeds through the provider seam
- **WHEN** the harness launches with its lab demo bundle present
- **THEN** the shell receives the resolved persona, presentation emphasis, handoff
  roles, and standard controls through the same provider override production uses
- **AND** the loaded configuration is subject to the same fail-closed
  ABSENT-versus-INVALID distinction

#### Scenario: Production stays naked
- **WHEN** the production entrypoint is built and inspected
- **THEN** it neither references nor bundles the lab demo bundle, and its default
  boot is naked mode

#### Scenario: Presentation-only law holds under the demo bundle
- **WHEN** the demo bundle is loaded
- **THEN** folding the deterministic intake seeds through the reducer yields the
  view-state the intake conformance gate declares, identical to naked mode
