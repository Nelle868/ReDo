# ``ReDo``

An iOS and iPadOS study app that brings back problems you got wrong so you can redo them on a schedule.

## Overview

ReDo is a SwiftUI study app for iPhone and iPad. You add a problem you missed, from a class, an exam, LeetCode or anywhere else, along with its solution, as text, a photo or an upload. When the problem comes due, ReDo shows only the problem. You answer as text, a photo or an upload, and AI grades your attempt against your saved solution as correct, partial, incorrect or invalid, with a sentence or two pointing at your first mistake. Only then is the solution revealed; blank, unreadable or copied answers are marked invalid and the solution stays hidden. A spaced schedule decides when each problem comes back, mastery ranks (Needs Work, Intermediate, Master) track your progress, and a daily goal of 2 redos keeps a streak going.

## Topics

### Essentials

- <doc:GradingARedo>
- <doc:MasteryAndScheduling>
- <doc:TestingWithoutTheNetwork>

### Grading

- ``Grading``
- ``GeminiGrader``
- ``FakeGrader``
- ``GradeResult``
- ``Verdict``

### Redo Flow

- ``RedoSession``

### Progress

- ``Problem``
- ``Attempt``
- ``Mastery``
- ``Streak``
