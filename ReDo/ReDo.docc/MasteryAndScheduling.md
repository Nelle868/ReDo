# Mastery and Scheduling Rules

See how each verdict changes a problem's mastery rank, flags and next due date.

## Overview

- ``Problem/record(_:)`` applies both sets of rules after every graded redo.
- A new problem starts at ``Mastery/needsWork`` with no flags, ``Problem/correctsTowardNext`` at 0, ``Problem/intervalDays`` at 1, and due one day after it's added.

## Ranks and Promotion

- Ranks from lowest to highest: ``Mastery/needsWork``, ``Mastery/intermediate``, ``Mastery/master``.
- Two correct verdicts at the current rank move a problem up one rank and reset progress to 0.
- A brand-new problem needs four correct verdicts to reach Master.

| Current state | Correct | Incorrect | Partial or invalid |
|---|---|---|---|
| Needs Work, red flag | Flag removed, progress 0, stays Needs Work | Stays flagged, progress 0 | No change |
| Needs Work, no flag | Progress +1; at 2, moves to Intermediate with progress 0 | Red flag added, progress 0 | No change |
| Intermediate | Progress +1; at 2, moves to Master with progress 0 | Moves to Needs Work, no flag, progress 0 | No change |
| Master | No change | Moves to Intermediate, progress 0 | No change |

## Red and Green Flags

- An incorrect verdict at Needs Work can't demote, so it sets ``Problem/hasRedFlag`` instead; moving down from Intermediate never adds one.
- While red-flagged, one correct verdict removes the flag and doesn't count toward promotion.
- ``Problem/hasGreenFlag`` is `true` exactly when the rank is Master; ``Problem/showsProgress`` hides `n/2` at Master and while red-flagged.

## Scheduling

- Every verdict except invalid changes ``Problem/intervalDays``, adds 1 to ``Problem/redoCount``, and sets ``Problem/nextDue`` to `intervalDays` days from now.
- Consecutive correct verdicts from a new problem give intervals of 3, 6, 12, 24… days.

| Verdict | New `intervalDays` | `redoCount` | `nextDue` |
|---|---|---|---|
| Correct | `max(3, intervalDays * 2)` | +1 | Now + `intervalDays` days |
| Partial | `max(1, intervalDays)` | +1 | Now + `intervalDays` days |
| Incorrect | `1` | +1 | Now + `intervalDays` days |
| Invalid | Unchanged | Unchanged | Unchanged |

## Sync Side Effects

- Every verdict, including invalid, sets ``Problem/updatedAt`` to now and ``Problem/needsUpload`` to `true`.
