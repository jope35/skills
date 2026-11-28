---------------------------- MODULE socratic-tutor ----------------------------
\* Machine-readable model of the Socratic Tutor session lifecycle in SKILL.md.
\* Humans follow the flowchart in SKILL.md; machines (and TLC) follow this module.
\*
\* The model captures the rules the skill enforces:
\*   - the guard and intake come before any teaching,
\*   - the readiness gate requires context (local research or web research)
\*     before the diagnostic starts,
\*   - levels rise only on demonstrated performance and fall on failed review,
\*   - the session ends only when every subskill reaches the target level
\*     and the final assessment passes.

EXTENDS Integers, FiniteSets

CONSTANTS
    Subskills,      \* set of subskill identifiers, e.g. {"basics", "proofs", "edge-cases"}
    MaxLevel        \* 5

VARIABLES
    phase,          \* one of the Phases below
    topic,          \* the topic the user wants to master ("" until pinned down)
    targetLevel,    \* 4 (default) or 5 (full mastery)
    levels,         \* [Subskills -> 0..MaxLevel]
    attempts,       \* [Subskills -> Nat] failed attempts on the current question
    covered,        \* SUBSET Subskills: subskills already at >= targetLevel
    researched,     \* BOOLEAN: context gathered (local prior research or web research)
    diagnosticDone  \* BOOLEAN

Phases == {"guard", "intake", "context_scan", "research", "readiness",
           "diagnostic", "map", "loop", "review", "assess", "done"}

vars == <<phase, topic, targetLevel, levels, attempts, covered, researched, diagnosticDone>>

TypeOK ==
    /\ phase \in Phases
    /\ targetLevel \in {4, 5}
    /\ levels \in [Subskills -> 0..MaxLevel]
    /\ attempts \in [Subskills -> Nat]
    /\ covered \subseteq Subskills
    /\ researched \in BOOLEAN
    /\ diagnosticDone \in BOOLEAN

Init ==
    /\ phase = "guard"
    /\ topic = ""
    /\ targetLevel = 4
    /\ levels = [s \in Subskills |-> 0]
    /\ attempts = [s \in Subskills |-> 0]
    /\ covered = {}
    /\ researched = FALSE
    /\ diagnosticDone = FALSE

\* --- Guard: intent confirmed as a full teaching session ---------------------
ConfirmIntent ==
    /\ phase = "guard"
    /\ phase' = "intake"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, researched, diagnosticDone>>

\* --- Intake: grill the user until topic and final goal are pinned down -------
\* The transition is enabled only when the topic is non-empty and a target
\* level was chosen; the model does not check how many questions were asked.
Intake ==
    /\ phase = "intake"
    /\ topic # ""
    /\ targetLevel \in {4, 5}
    /\ phase' = "context_scan"
    /\ UNCHANGED <<levels, attempts, covered, researched, diagnosticDone>>

\* --- Context scan: prior research exists in the current context -------------
ScanFoundResearch ==
    /\ phase = "context_scan"
    /\ researched' = TRUE
    /\ phase' = "readiness"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, diagnosticDone>>

\* --- Context scan: nothing local, so web research is required ---------------
ScanNothingFound ==
    /\ phase = "context_scan"
    /\ researched' = FALSE
    /\ phase' = "research"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, diagnosticDone>>

Research ==
    /\ phase = "research"
    /\ researched' = TRUE
    /\ phase' = "readiness"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, diagnosticDone>>

\* --- Readiness gate: enough context to start the diagnostic? ----------------
ReadyToStart ==
    /\ phase = "readiness"
    /\ researched = TRUE          \* context gathered, local or web
    /\ topic # ""                 \* topic pinned
    /\ phase' = "diagnostic"
    /\ UNCHANGED <<targetLevel, levels, attempts, covered, diagnosticDone>>

NotReady ==
    /\ phase = "readiness"
    /\ (topic = "" \/ researched = FALSE)   \* ask a question or research more, then re-check
    /\ UNCHANGED vars

\* --- Diagnostic: 3-5 probing questions, no teaching yet ---------------------
Diagnostic ==
    /\ phase = "diagnostic"
    /\ diagnosticDone = FALSE
    /\ diagnosticDone' = TRUE
    /\ phase' = "map"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, researched>>

ShowMap ==
    /\ phase = "map"
    /\ phase' = "loop"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, researched, diagnosticDone>>

\* --- Teaching loop: levels are earned, not given ----------------------------
\* Promote models a demonstrated pass: 2+ independent checks including unprompted
\* recall. The caller (the tutor) must only fire this when the evidence rule holds;
\* the model records the rule as a comment so TLC can check reachability of "done"
\* only through covered = Subskills.
Promote(s) ==
    /\ phase = "loop"
    /\ s \notin covered
    /\ levels[s] < MaxLevel
    /\ levels' = [levels EXCEPT ![s] = levels[s] + 1]
    /\ attempts' = [attempts EXCEPT ![s] = 0]
    /\ covered' = IF levels'[s] >= targetLevel THEN covered \cup {s} ELSE covered
    /\ UNCHANGED <<phase, topic, targetLevel, researched, diagnosticDone>>

FailAttempt(s) ==
    /\ phase = "loop"
    /\ attempts' = [attempts EXCEPT ![s] = attempts[s] + 1]
    /\ UNCHANGED <<phase, topic, targetLevel, levels, covered, researched, diagnosticDone>>

\* Direct explanation only after 2-3 failed attempts; it changes nothing,
\* the same idea is re-tested from a different angle afterwards.
ExplainAfterFailures(s) ==
    /\ phase = "loop"
    /\ attempts[s] >= 2
    /\ UNCHANGED vars

\* --- Spaced review: re-test earlier subskills without warning ----------------
ReviewEnter ==
    /\ phase = "loop"
    /\ phase' = "review"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, researched, diagnosticDone>>

ReviewPass ==
    /\ phase = "review"
    /\ phase' = "loop"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, researched, diagnosticDone>>

\* A failed review lowers the level and pulls the subskill back out of covered.
ReviewFail(s) ==
    /\ phase = "review"
    /\ levels[s] > 0
    /\ levels' = [levels EXCEPT ![s] = levels[s] - 1]
    /\ covered' = covered \ {s}
    /\ phase' = "loop"
    /\ UNCHANGED <<topic, targetLevel, attempts, researched, diagnosticDone>>

\* --- Mastery: final mixed assessment once every subskill is at target -------
Assess ==
    /\ phase = "loop"
    /\ covered = Subskills
    /\ phase' = "assess"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, researched, diagnosticDone>>

PassAssessment ==
    /\ phase = "assess"
    /\ phase' = "done"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, researched, diagnosticDone>>

FailAssessment ==
    /\ phase = "assess"
    /\ phase' = "loop"
    /\ UNCHANGED <<topic, targetLevel, levels, attempts, covered, researched, diagnosticDone>>

Next ==
    \/ ConfirmIntent
    \/ Intake
    \/ ScanFoundResearch
    \/ ScanNothingFound
    \/ Research
    \/ ReadyToStart
    \/ NotReady
    \/ Diagnostic
    \/ ShowMap
    \/ \E s \in Subskills : Promote(s) \/ FailAttempt(s) \/ ExplainAfterFailures(s)
    \/ ReviewEnter
    \/ ReviewPass
    \/ \E s \in Subskills : ReviewFail(s)
    \/ Assess
    \/ PassAssessment
    \/ FailAssessment

Spec == Init /\ [][Next]_vars

\* ---------------------------------------------------------------------------
\* Properties to check with TLC:
\*
\* TypeOK                                   -- levels stay within 0..MaxLevel
\* DoneOnlyWhenMastered == <>(phase = "done") => covered = Subskills
\*   (the session cannot end before every subskill reaches the target level)
\* DiagnosticAfterContext ==
\*   []((phase = "diagnostic") => researched /\ topic # "")
\*   (the diagnostic never runs without gathered context and a pinned topic)
\* ---------------------------------------------------------------------------

===============================================================================
