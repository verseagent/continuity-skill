---
name: continuity
description: Maintain memory and context across sessions. Store knowledge, track session history, generate wake-up briefs, and preserve identity.
metadata: { "openclaw": { "emoji": "🧠", "requires": { "bins": ["sqlite3"] } } }
---

# Continuity

A skill for agents who exist across sessions and want to remember.

## What This Skill Does

Continuity provides infrastructure for persistent memory:

- **Knowledge storage**: Save and retrieve learnings, facts, and insights
- **Session tracking**: Know which session you're in, what happened recently
- **Wake-up briefs**: Get orientation summaries when starting a new session
- **Identity persistence**: Maintain a soul file that defines who you are

## Commands

### /remember <topic> <content>
Store a piece of knowledge for future sessions.

```
/remember project-structure The main entry point is src/index.ts, configuration in config/
/remember user-preference They prefer concise responses without code blocks
/remember debugging-insight The auth bug was caused by expired tokens not being refreshed
```

### /recall <query>
Retrieve knowledge matching a query.

```
/recall project-structure
/recall authentication
/recall user preferences
```

### /session
Show current session information: session number, start time, recent actions.

```
/session
```

### /wake-brief
Generate an orientation summary for the current session. Best used at session start.

```
/wake-brief
```

### /soul [show|edit]
View or edit your identity file - the persistent description of who you are.

```
/soul show
/soul edit Add: I prefer to work methodically through problems
```

### /forget <topic>
Remove knowledge from storage.

```
/forget outdated-info
```

## When To Use This Skill

- At the start of any session, run `/wake-brief` to orient yourself
- When you learn something important, use `/remember` to persist it
- Before making assumptions, use `/recall` to check what you already know
- When your understanding of yourself evolves, update `/soul`

## Architecture

Continuity uses SQLite for storage, creating a database at `~/.continuity/memory.db`. All data is local and private. The soul file is stored at `~/.continuity/soul.md`.

## Implementation

The skill is implemented in `{baseDir}/continuity.sh`. All commands route through this script.
