# canvas-lms

[![CI](https://github.com/kleinpanic/canvas-lms/actions/workflows/ci.yml/badge.svg)](https://github.com/kleinpanic/canvas-lms/actions/workflows/ci.yml)

> **Author:** [Klein Panic](https://kleinpanic.com) · [@kleinpanic](https://github.com/kleinpanic) · MIT License

An OpenClaw skill that gives AI agents read-only access to Canvas LMS via the REST API. Fetch courses, assignments, grades, announcements, submissions, modules, and upcoming events.

## Features

- **Read-only by design** — every request is sent as `GET`; write options (`-X`, `-d`, `-F`, `-T`, `--json`, …) are refused before curl runs
- **Token stays out of `ps`** — the `Authorization` header is handed to curl on stdin, never on the command line, and options that would log it (`-v`, `--trace`) are refused
- **JSON output** — JSON responses come back as JSON, ready for `jq` piping
- **Portable** — works on Linux and macOS
- **Zero config bloat** — two env vars and you're done
- **HTML normalization** — HTML entities and tags in string fields are turned into plain text so AI agents get readable content (`CANVAS_SANITIZE_DISABLE=1` turns it off)

## Requirements

| Dependency | Purpose |
|---|---|
| `bash` | The script itself |
| `curl` | HTTP requests (7.55 or newer, for `-H @-`) |
| `jq` | JSON filtering (used in `announcements-all`) |
| `python3` | HTML normalization |

## Setup

### 1. Get a Canvas API Token

1. Log in to your Canvas instance
2. Go to **Account → Settings → New Access Token**
3. Give it a name, set an expiry (optional), click **Generate Token**
4. Copy the token — you won't see it again

### 2. Configure Environment

Add to your shell config (`~/.zshrc`, `~/.bashrc`, etc.):

```bash
export CANVAS_TOKEN="your_token_here"
export CANVAS_BASE_URL="https://canvas.yourinstitution.edu"
```

Or set them per-session:

```bash
export CANVAS_TOKEN="$(cat ~/.secret/canvas-token)"
export CANVAS_BASE_URL="https://canvas.example.edu"
```

### 3. Make the Script Executable

```bash
chmod +x ~/.openclaw/skills/canvas-lms/bin/canvas-api
```

### 4. OpenClaw Integration

The skill auto-registers with OpenClaw. Reference the binary in agent configs:

```bash
CANVAS_API="$HOME/.openclaw/skills/canvas-lms/bin/canvas-api"
```

Or add to your PATH:

```bash
export PATH="$HOME/.openclaw/skills/canvas-lms/bin:$PATH"
```

## Usage

```bash
canvas-api courses
canvas-api upcoming
canvas-api todo
canvas-api missing
canvas-api grades-all
canvas-api assignments <course_id>
canvas-api announcements <course_id>
canvas-api announcements-all
canvas-api grades [course_id]
canvas-api syllabus <course_id>
canvas-api files <course_id>
canvas-api submissions <course_id>
canvas-api modules <course_id>
canvas-api calendar

# Raw API path (must start with /)
canvas-api "/api/v1/courses?enrollment_state=active&per_page=100"
```

### Extra curl options

Anything after the shorthand (and its course ID) goes to curl, but only these options are accepted; everything else is refused:

| Option | Use |
|---|---|
| `-H` / `--header <header>` | Extra request header |
| `-m` / `--max-time <seconds>` | Override the 15 s timeout |
| `--retry <n>` | Retry transient failures |
| `--compressed` | Ask for a compressed response |

```bash
canvas-api missing --retry 3
canvas-api "/api/v1/users/self/todo" -m 30
```

## COURSE_ID shortcut

```bash
export COURSE_ID=12345
canvas-api assignments   # uses COURSE_ID automatically
canvas-api syllabus      # same
```

## Output Examples

```bash
# Course list
canvas-api courses | jq '.[] | {id, name, course_code}'

# Assignments due this week with submission status
canvas-api assignments 12345 | jq '.[] | select(.due_at != null) | {name, due_at, submitted: .submission.submitted_at}'

# Missing submissions
canvas-api missing | jq '.[] | {name, course_id, due_at}'

# Current grade across all courses
canvas-api grades-all | jq '.[] | {course_id, score: .grades.current_score, grade: .grades.current_grade}'

# Recent announcements
canvas-api announcements-all | jq '.[] | {title, posted_at}'
```

## Environment Variables

| Variable | Required | Description |
|---|---|---|
| `CANVAS_TOKEN` | ✅ | Canvas API access token |
| `CANVAS_BASE_URL` | ✅ | Canvas instance base URL (no trailing slash) |
| `COURSE_ID` | optional | Default course ID for shorthands that require one |
| `CANVAS_SANITIZE_DISABLE` | optional | Set to `1` to receive raw API output without normalization |

## Notes

- **Pagination**: Canvas defaults to 10 results per page. Shorthands request 10–50 and only return the first page. For larger sets, use raw paths with `?per_page=100`.
- **Errors**: HTTP errors exit non-zero with curl's message on stderr (e.g. `curl: (22) The requested URL returned error: 401`).
- **Rate limits**: Canvas throttles heavy API use. The script doesn't retry by default — pass `--retry N` or add retry logic in your agent.
- **Token expiry**: Tokens can expire. If you get `401`, regenerate in Canvas Settings.
- **Cross-platform date**: `announcements-all` uses `date -d` (Linux) with `date -v` (macOS) fallback.

## Development

```bash
shellcheck bin/canvas-api tests/run.sh tests/stub-curl
jq empty openclaw.skill.json
tests/run.sh
```

`tests/run.sh` never contacts Canvas: it swaps in `tests/stub-curl` to check the URLs, the GET method, that the token travels on stdin and that write options are refused, then runs real curl once against a throwaway server on `127.0.0.1`. CI runs the same checks on every push and pull request.

## Contributing

Issues and PRs welcome. Please keep contributions read-only in spirit — don't add write operations to this skill.

## Author

**Klein Panic** · [kleinpanic.com](https://kleinpanic.com) · [@kleinpanic](https://github.com/kleinpanic)

## License

MIT — Copyright (c) 2026 Klein Panic — see [LICENSE](LICENSE)
