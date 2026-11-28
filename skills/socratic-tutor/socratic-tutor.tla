---------------------------- MODULE socratic-tutor ----------------------------
\* Machine-readable model of the Socratic Tutor session lifecycle in SKILL.md.
\* Humans follow the flowchart in SKILL.md; machines (and TLC) follow this module.
\*
\* The model captures the rules the skill enforces:
\*   - the guard and intake come before any teaching,
\*   - the readiness gate requires a pinned topic, a stated goal, drafted
\*     subskills, and gathered context (local research or web research)
\*     before the diagnostic starts,
\*   - levels rise only on demonstrated performance and fall on failed review,
\*   - the session ends only when every subskill reaches the target level
\*     and the final assessment passes.

EXTENDS Integers

CONSTANTS
    Subskills,      \* set of subskill identifiers, e.g. {"basics", "proofs", "edge-cases"}
    TopicSet,       \* set of possible pinned topics; no element is ""
    MaxLevel        \* 5

VARIABLES
    phase,              \* one of the Phases below
    topic,              \* the topic the user wants to master ("" until pinned down)
    targetLevel,        \* 4 (default) or 5 (full mastery)
    goalStated,         \* BOOLEAN: the final goal was pinned down in intake
    subskillsDrafted,   \* BOOLEAN: 4-10 candidate subskills were drafted in intake
    levels,             \* [Subskills -> 0..MaxLevel]
    attempts,           \* [Subskills -> Nat] failed attempts on the current question
    covered,            \* SUBSET Subskills: subskills already at >= targetLevel
    researched,         \* BOOLEAN: context gathered (local prior research or web research)
    diagnosticDone      \* BOOLEAN

Phases == {"guard", "intake", "context_scan", "research", "readiness",
           "diagnostic", "map", "loop", "review", "assess", "done"}

vars == <<phase, topic, targetLevel, goalStated, subskillsDrafted, levels,
          attempts, covered, researched, diagnosticDone>>

TypeOK ==
    /\ phase \in Phases
    /\ topic \in TopicSet \cup {""}
    /\ targetLevel \in {4, 5}
    /\ goalStated \in BOOLEAN
    /\ subskillsDrafted \in BOOLEAN
    /\ levels \in [Subskills -> 0..MaxLevel]
    /\ attempts \in [Subskills -> Nat]
    /\ covered \subseteq Subskills
    /\ researched \in BOOLEAN
    /\ diagnosticDone \in BOOLEAN

Init ==
    /\ phase = "guard"
    /\ topic = ""
    /\ targetLevel = 4
    /\ goalStated = FALSE
    /\ subskillsDrafted = FALSE
    /\ levels = [s \in Subskills |-> 0]
    /\ attempts = [s \in Subskills |-> 0]
    /\ covered = {}
    /\ researched = FALSE
    /\ diagnosticDone = FALSE

\* --- Guard: intent confirmed as a full teaching session ---------------------
ConfirmIntent ==
    /\ phase = "guard"
    /\ phase' = "intake"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

\* --- Intake: grill the user one question at a time ---------------------------
\* Each action models one intake answer. The model does not check how many
\* questions were asked, only that each answer lands before the phase ends.
PinTopic(t) ==
    /\ phase = "intake"
    /\ t \in TopicSet
    /\ topic' = t
    /\ UNCHANGED <<phase, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

StateGoal ==
    /\ phase = "intake"
    /\ goalStated' = TRUE
    /\ UNCHANGED <<phase, topic, targetLevel, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

ChooseTarget ==
    /\ phase = "intake"
    /\ targetLevel' \in {4, 5}
    /\ UNCHANGED <<phase, topic, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

DraftSubskills ==
    /\ phase = "intake"
    /\ subskillsDrafted' = TRUE
    /\ UNCHANGED <<phase, topic, targetLevel, goalStated, levels,
                   attempts, covered, researched, diagnosticDone>>

\* Intake completes only when the topic is pinned, the goal is stated,
\* subskills are drafted, and a target level was chosen.
Intake ==
    /\ phase = "intake"
    /\ topic # ""
    /\ goalStated = TRUE
    /\ subskillsDrafted = TRUE
    /\ targetLevel \in {4, 5}
    /\ phase' = "context_scan"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

\* --- Context scan: prior research exists in the current context -------------
ScanFoundResearch ==
    /\ phase = "context_scan"
    /\ researched' = TRUE
    /\ phase' = "readiness"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, diagnosticDone>>

\* --- Context scan: nothing local, so web research is required ---------------
ScanNothingFound ==
    /\ phase = "context_scan"
    /\ researched' = FALSE
    /\ phase' = "research"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, diagnosticDone>>

Research ==
    /\ phase = "research"
    /\ researched' = TRUE
    /\ phase' = "readiness"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, diagnosticDone>>

\* --- Readiness gate: enough context to start the diagnostic? ----------------
\* All four prose criteria: topic pinned, goal stated, subskills drafted,
\* context gathered (local or web).
ReadyToStart ==
    /\ phase = "readiness"
    /\ researched = TRUE
    /\ topic # ""
    /\ goalStated = TRUE
    /\ subskillsDrafted = TRUE
    /\ phase' = "diagnostic"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

NotReady ==
    /\ phase = "readiness"
    /\ (topic = "" \/ goalStated = FALSE \/ subskillsDrafted = FALSE \/ researched = FALSE)
    /\ UNCHANGED vars

\* --- Diagnostic: 3-5 probing questions, no teaching yet ---------------------
Diagnostic ==
    /\ phase = "diagnostic"
    /\ diagnosticDone = FALSE
    /\ diagnosticDone' = TRUE
    /\ phase' = "map"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched>>

ShowMap ==
    /\ phase = "map"
    /\ phase' = "loop"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

\* --- Teaching loop: levels are earned, not given ----------------------------
\* Promote models a demonstrated pass: 2+ independent checks including unprompted
\* recall. The caller (the tutor) may only fire this when the evidence rule
\* holds; the model keeps Promote as the single level-raising transition so TLC
\* can verify "done" is reachable only through covered = Subskills.
Promote(s) ==
    /\ phase = "loop"
    /\ s \notin covered
    /\ levels[s] < MaxLevel
    /\ levels' = [levels EXCEPT ![s] = levels[s] + 1]
    /\ attempts' = [attempts EXCEPT ![s] = 0]
    /\ covered' = IF levels'[s] >= targetLevel THEN covered \cup {s} ELSE covered
    /\ UNCHANGED <<phase, topic, targetLevel, goalStated, subskillsDrafted,
                   researched, diagnosticDone>>

FailAttempt(s) ==
    /\ phase = "loop"
    /\ attempts' = [attempts EXCEPT ![s] = attempts[s] + 1]
    /\ UNCHANGED <<phase, topic, targetLevel, goalStated, subskillsDrafted, levels,
                   covered, researched, diagnosticDone>>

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
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

ReviewPass ==
    /\ phase = "review"
    /\ phase' = "loop"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

\* A failed review lowers the level and pulls the subskill back out of covered.
ReviewFail(s) ==
    /\ phase = "review"
    /\ levels[s] > 0
    /\ levels' = [levels EXCEPT ![s] = levels[s] - 1]
    /\ covered' = covered \ {s}
    /\ phase' = "loop"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, attempts,
                   researched, diagnosticDone>>

\* --- Mastery: final mixed assessment once every subskill is at target -------
Assess ==
    /\ phase = "loop"
    /\ covered = Subskills
    /\ phase' = "assess"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

PassAssessment ==
    /\ phase = "assess"
    /\ phase' = "done"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

FailAssessment ==
    /\ phase = "assess"
    /\ phase' = "loop"
    /\ UNCHANGED <<topic, targetLevel, goalStated, subskillsDrafted, levels,
                   attempts, covered, researched, diagnosticDone>>

Next ==
    \/ ConfirmIntent
    \/ \E t \in TopicSet : PinTopic(t)
    \/ StateGoal
    \/ ChooseTarget
    \/ DraftSubskills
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
\* Named properties to check with TLC (in addition to TypeOK):
\*
\* NeverDoneWithoutMastery ==
\*     [](phase = "done" => covered = Subskills)
\*   the session cannot end before every subskill reaches the target level
\*
\* DiagnosticAfterContext ==
\*     [](phase = "diagnostic" =>
\*         researched /\ topic # "" /\ goalStated /\ subskillsDrafted)
\*   the diagnostic never runs without a pinned topic, a stated goal,
\*   drafted subskills, and gathered context
\*
\* DoneReachable == <>(phase = "done")   \* the model does not deadlock
\* ---------------------------------------------------------------------------

NeverDoneWithoutMastery == [](phase = "done" => covered = Subskills)

DiagnosticAfterContext ==
    [](phase = "diagnostic" =>
        researched /\ topic # "" /\ goalStated /\ subskillsDrafted)

DoneReachable == <>(phase = "done")

===============================================================================
