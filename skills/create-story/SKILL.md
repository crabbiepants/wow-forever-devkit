---
name: create-story
description: >-
  Writes a WoW addon story with a background (the why), a description, and testable
  acceptance criteria, then creates or updates it as a GitHub issue. Use when the
  user asks to create, write, draft, or rewrite a story, issue, or ticket, asks to
  add or fix acceptance criteria (AC), or runs /create-story.
---

# Create a story

Someone who wasn't in the chat should be able to read the story, know why it matters, build it, and tell when it's done.

## Workflow

1. **Gather.** Use the chat first, then read the code and docs (`AGENTS.md`, `docs/decisions.md`, etc.) the story touches. Anything the story says about how the addon or WoW Forever works today must be checked, not remembered.
2. **Look for an existing story** with `gh issue list --state all`. If one covers it, offer to update that one.
3. **Settle open decisions.** If an answer would change the scope or the AC, ask the user (using `ask_question` for multi-choice decisions, with a recommendation). List smaller unknowns under Open questions. Never write a guess as a fact.
4. **Draft** with the template below, then run the pre-creation check.
5. **Create it** right away if the user asked for it. Write the body to a temp file, then run `gh issue create --title "..." --body-file <file>`. Only use labels the repo already has. To update an existing issue, use `gh issue edit <number> --body-file <file>`, keeping any boxes already checked.
6. **Read it back** with `gh issue view` to confirm it saved. Reply with the link, a one- or two-sentence summary, and any decision still needed.

## Template

Title: the outcome in plain words, starting with a verb. No "As a...".

```markdown
## Background

Why this matters: what happens today, who it affects, and why it's worth doing now. Include the
evidence or the decision behind it, with links.

## Description

As a [who], I want [what], so that [benefit].

What changes, in a short paragraph or a few bullets. Say what it should do, not how to code it, unless
the approach is already decided.

## Acceptance criteria

- [ ] **[Short name]:** Given [starting point], when [action], then [result you can see].

## Out of scope

- [What a reader might expect that isn't included]

## Open questions

- [Question, and what it affects]
```

Background, Description, and Acceptance criteria are always included. Leave out Out of scope or Open questions when they'd be empty. Add **Technical notes** only for facts that save time later, such as function names or a known WoW Forever client limit.

## Acceptance criteria

- One result each. If one line holds two results, split it.
- Someone other than the author can answer yes or no. Replace "fast", "easy", "properly", and "works" with a number or something you can see.
- Describe the result, not the task. "Remove the setup code" is a task. "The window opens with nothing to set up first" is a result. Tasks go in the Description or Technical notes.
- Cover the normal case, then the edge cases that apply: a new character, empty state, in combat, each relevant form/class/race, low levels, both factions, and existing players upgrading with saved settings.
- State what must **not** change when backward compatibility or player setup is at risk (existing behavior, keybinds, bars, macros, SavedVariables).
- Use Given/When/Then for behavior. A plain statement is fine for docs, screenshots, or licensing.
- Mark criteria that need live testing with `(Try in the game)`, because automated tests use a pretend WoW or Retail-profile smoke simulator.
- Aim for 3 to 8 criteria. More than that usually means it should be split—suggest how, and let the user decide.

**Example**

Weak: `- [ ] Dragging works properly and handles combat`

Better:

```markdown
- [ ] **Swap:** Given two slots that each have an item, when I drag one onto the other, then they trade places. (Try in the game)
- [ ] **In combat:** Given I'm in combat, when I drag an item, then nothing moves. (Try in the game)
- [ ] **In combat message:** Given I'm in combat, when I drag an item, then a chat message says why it can't move.
```

## Check before creating

- [ ] The Background makes sense to someone new and explains *why*, not just *what*.
- [ ] Every AC is testable, and together they cover everything in the Description.
- [ ] Nothing in the AC is missing from the Description, and nothing contradicts Out of scope.
- [ ] Claims about how the addon and WoW Forever work today were verified.
- [ ] It follows global and local `AGENTS.md`: fits the addon's goal, stays backward compatible (opt-in for behavior changes), uses native UI with no hacks, and includes no real names, character names, or employer details.
