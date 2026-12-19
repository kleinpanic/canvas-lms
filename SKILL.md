---
name: canvas-lms
version: 1.0.0
description: Read-only Canvas LMS API wrapper for OpenClaw agents. Fetch courses, assignments, grades, announcements, submissions, modules, and upcoming events via the Canvas REST API.
author: Klein Panic <kleinpanic>
homepage: https://github.com/kleinpanic/canvas-lms
license: MIT
---

# Canvas LMS Skill

Use `bin/canvas-api` (installed to `~/.openclaw/skills/canvas-lms/bin/canvas-api`) to interact with Canvas LMS.

## Requirements

- `curl`, `jq`, `python3` in PATH
- `CANVAS_TOKEN` — your Canvas API token (Settings → New Access Token in Canvas)
- `CANVAS_BASE_URL` — your institution's Canvas URL (e.g. `https://canvas.university.edu`)

Both env vars must be exported before calling the script.

## Usage

```bash
CANVAS_API="$HOME/.openclaw/skills/canvas-lms/bin/canvas-api"

# Shorthands
$CANVAS_API courses
$CANVAS_API upcoming
$CANVAS_API todo
$CANVAS_API missing
$CANVAS_API calendar
$CANVAS_API grades-all
$CANVAS_API assignments <course_id>
$CANVAS_API announcements <course_id>
$CANVAS_API announcements-all
$CANVAS_API grades [course_id]
$CANVAS_API syllabus <course_id>
$CANVAS_API files <course_id>
$CANVAS_API submissions <course_id>
$CANVAS_API modules <course_id>

# Raw API path (must start with /)
$CANVAS_API "/api/v1/courses?enrollment_state=active&per_page=50"

# Allowed extra curl options: -H/--header, -m/--max-time, --retry, --compressed
$CANVAS_API missing --retry 3
```

## Shorthands Reference

| Shorthand | What it fetches |
|---|---|
| `courses` | All active enrolled courses with scores |
| `upcoming` | Upcoming events across all courses |
| `todo` | Current to-do items |
| `missing` | Missing/overdue submissions |
| `calendar` | Upcoming calendar events |
| `assignments <id>` | Course assignments sorted by due date, with submission status |
| `announcements <id>` | Recent announcements for a course (last 10) |
| `announcements-all` | Announcements across all courses (last 14 days) |
| `grades [id]` | Grades for a course, or all courses if no ID |
| `grades-all` | Grade summary across all active courses |
| `syllabus <id>` | Course syllabus body |
| `files <id>` | Course files, most recent first |
| `submissions <id>` | Your submissions with comments, attachments, and history |
| `modules <id>` | Course modules and their items |

## COURSE_ID

Set `COURSE_ID` env var to use as a default for shorthands that require a course ID:

```bash
export COURSE_ID=12345
$CANVAS_API assignments       # uses COURSE_ID=12345
$CANVAS_API syllabus          # uses COURSE_ID=12345
```

## Output

JSON responses are printed as JSON, with HTML entities and tags in string fields turned into plain text (set `CANVAS_SANITIZE_DISABLE=1` for the raw body). Pipe to `jq` for filtering:

```bash
# Get just course names and IDs
$CANVAS_API courses | jq '.[] | {id, name}'

# Assignments due this week
$CANVAS_API assignments 12345 | jq '.[] | select(.due_at != null) | {name, due_at, points_possible}'

# Missing submissions summary
$CANVAS_API missing | jq '.[] | {name: .name, course: .course_id, due: .due_at}'

# Current grades
$CANVAS_API grades-all | jq '.[] | {course: .course_id, score: .grades.current_score}'

# Cross-course announcements
$CANVAS_API announcements-all | jq '.[] | {title, posted_at, message: .message[:200]}'
```

## Error Handling

The script exits non-zero on:
- Missing `CANVAS_TOKEN` or `CANVAS_BASE_URL`
- Missing dependencies (`curl`, `jq`, `python3`)
- Attempt to use write methods or send data (`-X`, `-d`, `-F`, `-T`, `--json`, …)
- Any extra argument that isn't an allowed curl option
- Unknown shorthand, or a course-ID shorthand with no ID
- An HTTP error (curl prints e.g. `curl: (22) The requested URL returned error: 401` on stderr)

Canvas paginates responses (10 per page by default; the shorthands ask for 10–50 and return only the first page). For endpoints with many records, use raw paths with `per_page=100`.

Common HTTP status codes:
- `401` — invalid/expired token; regenerate in Canvas → Settings → Access Tokens
- `403` — you don't have access to this resource
- `404` — course/resource not found (check course ID)
- `422` — bad request parameters
- `429` — rate limited; wait and retry

## Notes

- **Read-only by design.** Every request is a `GET` and write options are refused. Agents must never submit assignments, upload files, or post to Canvas on the user's behalf.
- Pagination: shorthands return only the first page (up to 50 results). Use raw paths with `per_page=100` for larger result sets.
- The `courses` shorthand only returns active enrollments. To see all courses: `$CANVAS_API "/api/v1/courses?per_page=100"`
