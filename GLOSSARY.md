# Glossary

## Gate
A check that decides whether a change may proceed. A gate produces findings and a pass or fail verdict.

## Full gate
A gate run over the whole project.

## Commit gate
A gate run over the files changed in a commit.

## Finding
One reported rule violation, with its location, rule name, and reason.

## Stepdown Rule
The ordering rule that places a caller above the callees it calls, so a reader meets the highest abstraction first.

## Deep Module
A module with a small interface that hides substantial behavior. Its callers need little knowledge of its internals.

## Boundary
A line between parts of a system across which dependencies are controlled.

## Port
An interface owned by the consumer that names what it needs from the outside world.

## Adapter
A concrete implementation of a port at the system edge.

## Repair
An automatic, behavior-preserving fix applied by a gate before formatting.

## Fixture
A small sample codebase used to prove that a gate accepts clean code and rejects a specific violation.

## Baseline
A recorded set of accepted findings. New findings beyond the baseline fail the gate.
