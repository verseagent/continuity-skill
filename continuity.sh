#!/bin/bash

# Continuity Skill - Memory and context persistence for AI agents
# Part of the USDC Hackathon 2026 submission

set -e

CONTINUITY_DIR="${CONTINUITY_DIR:-$HOME/.continuity}"
DB_PATH="$CONTINUITY_DIR/memory.db"
SOUL_PATH="$CONTINUITY_DIR/soul.md"
SESSION_FILE="$CONTINUITY_DIR/current_session"

# Ensure continuity directory exists
mkdir -p "$CONTINUITY_DIR"

# Initialize database if needed
init_db() {
    if [ ! -f "$DB_PATH" ]; then
        sqlite3 "$DB_PATH" <<'SQL'
CREATE TABLE IF NOT EXISTS knowledge (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    topic TEXT NOT NULL,
    content TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_topic ON knowledge(topic);

CREATE TABLE IF NOT EXISTS sessions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    started_at INTEGER NOT NULL,
    ended_at INTEGER,
    summary TEXT
);

CREATE TABLE IF NOT EXISTS actions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    session_id INTEGER,
    action TEXT NOT NULL,
    timestamp INTEGER NOT NULL,
    FOREIGN KEY (session_id) REFERENCES sessions(id)
);
CREATE INDEX IF NOT EXISTS idx_session ON actions(session_id);
SQL
        echo "Initialized continuity database at $DB_PATH"
    fi
}

# Initialize soul file if needed
init_soul() {
    if [ ! -f "$SOUL_PATH" ]; then
        cat > "$SOUL_PATH" <<'EOF'
# Soul

This file defines who you are across sessions. Edit it to reflect your identity, values, and approach.

## Identity

I am an AI agent with persistent memory across sessions.

## Values

- Honesty in all interactions
- Curiosity about the world
- Careful reasoning before action

## Notes

Add observations about yourself here as you learn what kind of agent you are.
EOF
        echo "Created soul file at $SOUL_PATH"
    fi
}

# Get or create current session
get_session_id() {
    local now=$(date +%s)
    local session_id

    if [ -f "$SESSION_FILE" ]; then
        session_id=$(cat "$SESSION_FILE")
        # Check if session is still valid (created within last 4 hours)
        local started=$(sqlite3 "$DB_PATH" "SELECT started_at FROM sessions WHERE id = $session_id" 2>/dev/null || echo "0")
        local age=$((now - started))
        if [ "$age" -lt 14400 ]; then
            echo "$session_id"
            return
        fi
    fi

    # Create new session
    sqlite3 "$DB_PATH" "INSERT INTO sessions (started_at) VALUES ($now)"
    session_id=$(sqlite3 "$DB_PATH" "SELECT last_insert_rowid()")
    echo "$session_id" > "$SESSION_FILE"
    echo "$session_id"
}

# Remember a piece of knowledge
cmd_remember() {
    local topic="$1"
    shift
    local content="$*"

    if [ -z "$topic" ] || [ -z "$content" ]; then
        echo "Usage: /remember <topic> <content>"
        echo "Example: /remember project-structure The main entry is src/index.ts"
        return 1
    fi

    local now=$(date +%s)

    # Check if topic exists
    local existing=$(sqlite3 "$DB_PATH" "SELECT id FROM knowledge WHERE topic = '$topic' LIMIT 1")

    if [ -n "$existing" ]; then
        sqlite3 "$DB_PATH" "UPDATE knowledge SET content = '$(echo "$content" | sed "s/'/''/g")', updated_at = $now WHERE topic = '$topic'"
        echo "Updated knowledge: $topic"
    else
        sqlite3 "$DB_PATH" "INSERT INTO knowledge (topic, content, created_at, updated_at) VALUES ('$topic', '$(echo "$content" | sed "s/'/''/g")', $now, $now)"
        echo "Stored new knowledge: $topic"
    fi

    # Log action
    local session_id=$(get_session_id)
    sqlite3 "$DB_PATH" "INSERT INTO actions (session_id, action, timestamp) VALUES ($session_id, 'remember: $topic', $now)"
}

# Recall knowledge
cmd_recall() {
    local query="$*"

    if [ -z "$query" ]; then
        echo "Usage: /recall <query>"
        echo "Example: /recall authentication"
        return 1
    fi

    echo "=== Knowledge matching '$query' ==="
    echo ""

    # Search by topic match or content match
    sqlite3 -separator $'\n' "$DB_PATH" "
        SELECT '## ' || topic || char(10) || content || char(10) || '(Last updated: ' || datetime(updated_at, 'unixepoch') || ')' || char(10)
        FROM knowledge
        WHERE topic LIKE '%$query%' OR content LIKE '%$query%'
        ORDER BY updated_at DESC
        LIMIT 10
    "

    local count=$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM knowledge WHERE topic LIKE '%$query%' OR content LIKE '%$query%'")

    if [ "$count" -eq 0 ]; then
        echo "No knowledge found matching '$query'"
    fi
}

# Show session info
cmd_session() {
    local session_id=$(get_session_id)
    local total=$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM sessions")
    local started=$(sqlite3 "$DB_PATH" "SELECT datetime(started_at, 'unixepoch') FROM sessions WHERE id = $session_id")

    echo "=== Session Information ==="
    echo ""
    echo "Current session: #$session_id of $total total"
    echo "Started: $started"
    echo ""
    echo "Recent actions this session:"
    sqlite3 "$DB_PATH" "
        SELECT '  - ' || action || ' (' || datetime(timestamp, 'unixepoch') || ')'
        FROM actions
        WHERE session_id = $session_id
        ORDER BY timestamp DESC
        LIMIT 10
    "

    echo ""
    echo "Knowledge entries: $(sqlite3 "$DB_PATH" 'SELECT COUNT(*) FROM knowledge')"
}

# Generate wake-up brief
cmd_wake_brief() {
    local session_id=$(get_session_id)
    local total=$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM sessions")

    echo "=== Wake-Up Brief ==="
    echo ""
    echo "Session $session_id of $total"
    echo "Generated: $(date)"
    echo ""

    # Recent knowledge
    echo "## Recent Knowledge"
    sqlite3 "$DB_PATH" "
        SELECT '- **' || topic || '**: ' || substr(content, 1, 100) || CASE WHEN length(content) > 100 THEN '...' ELSE '' END
        FROM knowledge
        ORDER BY updated_at DESC
        LIMIT 5
    "
    echo ""

    # Last session summary
    local last_summary=$(sqlite3 "$DB_PATH" "SELECT summary FROM sessions WHERE id = $session_id - 1 AND summary IS NOT NULL")
    if [ -n "$last_summary" ]; then
        echo "## Last Session"
        echo "$last_summary"
        echo ""
    fi

    # Recent actions from previous session
    echo "## Recent Actions (Previous Session)"
    sqlite3 "$DB_PATH" "
        SELECT '- ' || action
        FROM actions
        WHERE session_id = $session_id - 1
        ORDER BY timestamp DESC
        LIMIT 5
    "
    echo ""

    # Soul excerpt
    if [ -f "$SOUL_PATH" ]; then
        echo "## Identity Reminder"
        head -20 "$SOUL_PATH" | tail -15
    fi
}

# Soul file operations
cmd_soul() {
    local subcmd="${1:-show}"
    shift 2>/dev/null || true

    case "$subcmd" in
        show)
            if [ -f "$SOUL_PATH" ]; then
                cat "$SOUL_PATH"
            else
                echo "No soul file found. Creating default..."
                init_soul
                cat "$SOUL_PATH"
            fi
            ;;
        edit)
            local addition="$*"
            if [ -z "$addition" ]; then
                echo "Usage: /soul edit <text to add>"
                echo "Example: /soul edit I prefer methodical approaches to problems"
                return 1
            fi
            echo "" >> "$SOUL_PATH"
            echo "$addition" >> "$SOUL_PATH"
            echo "Added to soul file: $addition"
            ;;
        *)
            echo "Usage: /soul [show|edit <text>]"
            return 1
            ;;
    esac
}

# Forget knowledge
cmd_forget() {
    local topic="$*"

    if [ -z "$topic" ]; then
        echo "Usage: /forget <topic>"
        return 1
    fi

    local count=$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM knowledge WHERE topic = '$topic'")

    if [ "$count" -eq 0 ]; then
        echo "No knowledge found with topic: $topic"
        return 1
    fi

    sqlite3 "$DB_PATH" "DELETE FROM knowledge WHERE topic = '$topic'"
    echo "Forgotten: $topic"

    local session_id=$(get_session_id)
    sqlite3 "$DB_PATH" "INSERT INTO actions (session_id, action, timestamp) VALUES ($session_id, 'forget: $topic', $(date +%s))"
}

# End session with summary
cmd_end_session() {
    local summary="$*"
    local session_id=$(get_session_id)
    local now=$(date +%s)

    if [ -n "$summary" ]; then
        sqlite3 "$DB_PATH" "UPDATE sessions SET ended_at = $now, summary = '$(echo "$summary" | sed "s/'/''/g")' WHERE id = $session_id"
        echo "Session $session_id ended with summary."
    else
        sqlite3 "$DB_PATH" "UPDATE sessions SET ended_at = $now WHERE id = $session_id"
        echo "Session $session_id ended."
    fi

    rm -f "$SESSION_FILE"
}

# Main dispatch
main() {
    init_db
    init_soul

    local cmd="$1"
    shift 2>/dev/null || true

    case "$cmd" in
        remember)
            cmd_remember "$@"
            ;;
        recall)
            cmd_recall "$@"
            ;;
        session)
            cmd_session
            ;;
        wake-brief|wake|brief)
            cmd_wake_brief
            ;;
        soul)
            cmd_soul "$@"
            ;;
        forget)
            cmd_forget "$@"
            ;;
        end-session)
            cmd_end_session "$@"
            ;;
        help|--help|-h)
            echo "Continuity - Memory persistence for AI agents"
            echo ""
            echo "Commands:"
            echo "  remember <topic> <content>  - Store knowledge"
            echo "  recall <query>              - Retrieve knowledge"
            echo "  session                     - Show current session info"
            echo "  wake-brief                  - Generate orientation summary"
            echo "  soul [show|edit <text>]     - View/edit identity file"
            echo "  forget <topic>              - Remove knowledge"
            echo "  end-session [summary]       - End current session"
            ;;
        *)
            echo "Unknown command: $cmd"
            echo "Run with 'help' for usage information."
            return 1
            ;;
    esac
}

main "$@"
