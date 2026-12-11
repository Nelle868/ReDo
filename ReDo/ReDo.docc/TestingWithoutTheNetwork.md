# Testing Without the Network

Grade redos in tests, previews and the simulator without calling Gemini.

## Overview

- ``RedoSession`` grades through the ``Grading`` protocol, so any grader can be swapped in.
- ``FakeGrader`` returns a fixed result after a short delay and makes no network calls, so it uses none of the Gemini quota.

## The Grading Protocol

- ``Grading`` has one requirement, ``Grading/grade(problem:solution:attempt:)``, which takes the problem, solution and attempt as text, a photo, or both.
- ``RedoSession/init(problem:makeGrader:)`` takes a closure that creates the grader; it defaults to ``GeminiGrader``.
- The closure runs on every submit, and an error it throws is handled like a grading error.

## Using FakeGrader in Unit Tests

- ``FakeGrader`` waits 600 ms, then returns ``FakeGrader/result``: by default ``Verdict/correct`` with "Looks right."
- Set ``FakeGrader/result`` to test other verdicts, for example ``Verdict/invalid`` to check that the solution stays hidden.
- Pair it with an in-memory model container so tests touch neither the network nor the on-disk store.

## Running the App with -FakeGrader

- Launching with the `-FakeGrader` argument makes ``LaunchOptions/makeGrader()`` return ``FakeGrader`` instead of ``GeminiGrader``.
- Add it in Xcode under Product > Scheme > Edit Scheme > Run > Arguments; the UI tests launch with it.
- Every redo is graded correct in this mode, so it can't exercise the partial, incorrect or invalid paths.
