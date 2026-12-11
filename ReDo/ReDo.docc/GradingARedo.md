# Grading a Redo

Follow one redo from the user's answer, through AI grading, to the solution reveal.

## Overview

- A ``RedoSession`` holds the state of one redo of one ``Problem`` and moves through ``RedoSession/Phase``.
- The solution may be shown only when ``RedoSession/canRevealSolution`` is `true`, which happens only in the ``RedoSession/Phase/graded(_:)`` phase.

## Answering the Problem

- The session starts in ``RedoSession/Phase/attempting``; the user answers with a photo (``RedoSession/attemptImage``) or typed text (``RedoSession/attemptText``).
- ``RedoSession/isTypingAnswer`` picks which one is graded; the other is ignored even if set.
- ``RedoSession/hasAttempt`` must be `true` before submitting; whitespace-only text doesn't count.

## Submitting for Grading

- ``RedoSession/submit(context:)`` cleans up typed text (smart punctuation, blank lines, tabs) and moves to ``RedoSession/Phase/grading``.
- It sends the saved problem, the saved solution and the answer to the ``Grading`` implementation, each as text, a photo, or both.
- ``GeminiGrader`` makes one request to Gemini and returns a ``GradeResult``.

## Revealing the Solution

- A ``Verdict/correct``, ``Verdict/partial`` or ``Verdict/incorrect`` verdict moves to ``RedoSession/Phase/graded(_:)`` and the solution can be shown.
- An ``Attempt`` is saved with the verdict and feedback, and ``Problem/record(_:)`` updates mastery and the schedule.
- The attempt photo is not saved; the ``Attempt`` stores an empty image.

## Keeping the Solution Hidden for Invalid Answers

- A ``Verdict/invalid`` verdict (blank, unreadable, wrong problem, or a copy of the solution) moves to ``RedoSession/Phase/rejected(_:)`` with the feedback.
- The attempt is still saved, but ``Problem/record(_:)`` leaves mastery and the schedule unchanged.
- The photo is cleared so the user can retake it; typed text is kept so it can be edited.

## Retrying After Errors

- Any thrown error moves to ``RedoSession/Phase/failed(_:)`` with the error's message, and nothing is saved.
- ``GeminiGrader`` throws ``GraderError/rateLimited`` for HTTP 429 and 503, and ``GraderError/badResponse`` for other failures; network errors are passed through.
- The answer is kept, so submitting again retries with the same photo or text.
