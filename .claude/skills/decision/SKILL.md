---
name: decision
description: Record a technical decision in docs/decisions. Use when we choose between tools or designs, or reverse an earlier choice.
argument-hint: "[what was decided]"
---
Record this decision: $ARGUMENTS

1. Read the existing files in `docs/decisions/`. If one covers this, mark it superseded
   and link the new one. Never rewrite history.
2. Create `docs/decisions/NNNN-short-title.md` with the next number, in this shape:
   - **Status and date**
   - **Context**: the problem and what limits us, in two or three sentences
   - **Decision**: one sentence
   - **Alternatives**: a table of option, strength, and why not here
   - **Consequences**: include the downsides we accept
   - **Revisit when**: the change that would make us choose differently
3. Keep it under one page. If I have not given the reason, ask me. Do not invent one.
