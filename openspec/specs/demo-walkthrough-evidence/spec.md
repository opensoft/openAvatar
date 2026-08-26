# demo-walkthrough-evidence Specification

## Purpose
TBD - created by archiving change harden-patient-intake-demo-release. Update Purpose after archive.
## Requirements
### Requirement: A real platform window drives the patient-intake demo
The release MUST include an automated walkthrough that launches the actual lab
entrypoint as a real desktop application on the Linux platform device and drives
the disk-backed patient-intake demo through named presentation checkpoints. A
widget-only test MUST NOT satisfy this requirement, because the limitation being
closed is precisely the absence of a platform window and runner.

#### Scenario: Default launch shows the curated intake track
- **WHEN** the launched application window reaches its settled initial frame
- **THEN** the five patient-intake seeds appear in their fixed presenter order
- **AND** the first seed is selected with a non-zero frame total rather than an
  empty track

#### Scenario: Happy path reaches its completed outcome
- **WHEN** the walkthrough advances every frame of the happy-path seed
- **THEN** the production shell renders the completed outcome slot
- **AND** the session never enters the fail-closed blocked avatar state

#### Scenario: Presenter-only surfaces work in the platform window
- **WHEN** the walkthrough enables the Advanced seed selector and switches to the
  kiosk viewport
- **THEN** non-intake seeds become reachable
- **AND** the kiosk surface renders at its exact declared size with the harness
  chrome hidden

#### Scenario: Domain identity survives the whole walkthrough
- **WHEN** the walkthrough moves between presentation emphases and into kiosk
- **THEN** the persona surface keeps its stable identity keying without being
  re-invented or dropped

### Requirement: Walkthrough evidence is dated, reproducible, and non-sensitive
The walkthrough MUST produce a dated record containing the exact toolchain,
the commands run and their outcomes, the distinct production and lab payload
digests, and hashes of every retained checkpoint. The record MUST contain no
credential, provider secret, tenant identifier, or real patient data, and its
checkpoints MUST be drawn only from released synthetic fixtures and the synthetic
demo bundle.

#### Scenario: Evidence written from actual outputs
- **WHEN** the record is authored
- **THEN** every command result and digest in it comes from a run that actually
  executed, and no result is recorded in advance of its command

#### Scenario: Sensitive-content scan before commit
- **WHEN** the retained checkpoints and record are prepared for commit
- **THEN** they are scanned for credential, tenant, and patient identifiers, and
  the scan outcome is stated in the record

#### Scenario: Checkpoints retained by CI
- **WHEN** the walkthrough runs on the platform leg of CI
- **THEN** the named checkpoints are retained as build artifacts, and an empty
  checkpoint set fails the step rather than passing silently

### Requirement: The walkthrough states its limitations plainly
The record MUST state the actual mechanism and boundary of its evidence: that a
virtual display proves platform launch, rendering, and interaction but is not a
physical-monitor ergonomics study or a live assistive-technology audit, and how
the checkpoint images were captured if the platform's screenshot channel was
unavailable. It MUST NOT claim a manual usability or accessibility audit.

#### Scenario: Virtual display recorded as such
- **WHEN** the walkthrough runs on a virtual display
- **THEN** the record names the virtual display and its geometry, and does not
  describe the run as a physical-desktop or manual session

#### Scenario: Capture mechanism disclosed
- **WHEN** checkpoints are captured from inside the application process rather
  than by a compositor-level screen grab
- **THEN** the record says so and states what the images therefore exclude

#### Scenario: Accessibility claims stay with their gate
- **WHEN** the record discusses accessibility
- **THEN** it attributes automated accessibility evidence to the existing
  in-process accessibility gate and makes no new assistive-technology claim

### Requirement: Prior validation records are immutable
An existing dated validation record MUST NOT be rewritten to remove a limitation
it honestly recorded. A later record MAY supersede specific limitations for a
named purpose, and MUST say which limitations it supersedes and for what purpose.

#### Scenario: Superseding without rewriting
- **WHEN** the new record closes the windowed-device and packaged-build
  limitations
- **THEN** the earlier record is left byte-unchanged and the new record names
  those two limitations as superseded for demo-release readiness

#### Scenario: Records are reachable
- **WHEN** a new record is added to the documentation tree
- **THEN** it is linked from the documentation index rather than left orphaned

