# repowatch

A GitHub watch bot written in [moss](https://github.com/shamilhabeebnelli/moss). It watches the
`DeNelli-Go` organisation and the `shamilhabeebnelli` profile and reports every change it finds, in one
Telegram message per cycle.

## What it reports

A star, a star removed, a fork, a fork deleted, someone watching a repo, someone who stopped watching,
a new follower, a follower who left, a new repo, a repo that is gone, a release, an issue opened or
closed, a pull request opened, merged or closed, an org member added, a repo made public, a description
change, a repo archived or unarchived.

Pushes are not reported on purpose: his own commits would drown everything else. Add `PushEvent` in
`src/feed.moss` if that changes.

## How it learns

There are no webhooks and no notification polling. A webhook needs an org-admin hook and a public
endpoint, and a deleted fork fires no webhook at all. The notifications API only covers what GitHub
decides to notify his account.

Every cycle it reads, from the REST API:

- the org events feed and the profile events feed, which name who did what: star, fork, new repo,
  release, issue, pull request, org member, repo deleted, made public;
- the org repo list and the profile repo list, which carry the star, fork and open-issue counts and the
  description, archive flag and push time;
- the profile, for the follower count;
- a rotating slice of repos, for the watcher count.

The events feed is what names people. The counts are what prove something changed when the feed cannot:
a deleted fork, an unstar, a watcher leaving, a repo removed, or anything that happened while the bot
was down. When a count moves and the feed did not name it, the bot fetches the list behind that count
and names the change itself. That is why a fork deletion is reported at all: nothing in the API emits it
as an event, so the state remembers the fork set of every repo that has forks, and a fork that is no
longer in that set was deleted.

A cycle is about 21 requests: two feeds, two or three repo pages, the profile, sixteen watcher reads.
At ten minutes that is roughly 126 requests an hour against the 5000 an hour a token allows.

## How it remembers

One JSON file, `STATE_PATH`, default `data/state.json`, `/data/state.json` on Railway behind a volume.
It holds the repo snapshot, the known fork, star, watcher and follower lists, the newest event id per
feed, and the last 500 event keys it has reported.

Every write goes to a temporary file and is renamed into place, so a container killed mid-write cannot
leave half a file behind. Each event has a key: the event id for anything the feed named, the kind, the
repo and the person for anything the counts named. A restart re-detects nothing it already reported.

A first run with no state primes silently: it records the world as it is and sends one line saying what
it is watching. A run that finds the volume empty does the same, which is the honest behaviour: better
one line than a hundred backlog messages.

## Where messages go

The destination is a group, and the bot finds it by itself. When it is added to a group it receives a
`my_chat_member` update carrying that chat's id and title. If no destination is saved yet, it saves that
one and posts one short hello there, so it is obvious the wiring worked. Once a destination is saved,
every other group is ignored and the first one is logged as ignored.

`/where` in the group, or in any chat the bot is in, answers with the saved chat id and title. The
startup log prints the same line, so the destination can be confirmed without the dashboard.

`src/tg.moss` is the only module that talks to Telegram. With `BOT_TOKEN` set it posts through the Bot
API; without it every message goes to the log instead, so the bot can run and record events before a
token exists. `CHAT_ID` is an optional override that seeds the destination, which is how the tests
drive it.

The bot calls `getUpdates` only for the group-add event and for `/where`; it never answers anything
else.

## Settings

| name | default | meaning |
| --- | --- | --- |
| `GITHUB_TOKEN` | none | classic token with `repo` and `workflow`. Without it the bot refuses to start. |
| `BOT_TOKEN` | none | Telegram bot token. Without it, messages go to the log. |
| `CHAT_ID` | none | optional override that seeds the destination, for tests and manual runs. |
| `STATE_PATH` | `data/state.json` | where the memory lives. |
| `INTERVAL_SECONDS` | `600` | time between cycles. |
| `WATCH_SLICE` | `16` | how many repos are checked for watchers per cycle. |
| `TZ_OFFSET_MINUTES` | `330` | the clock in the message, IST by default. |
| `RUN_ONCE` | none | `1` runs one cycle and exits, which is how the tests drive it. |
| `GITHUB_API_BASE`, `TELEGRAM_API_BASE` | the real ones | pointed at `fake/server.moss` by the tests. |

Neither token is ever printed, written to the repo or put in an image: both are read from the
environment and both are scrubbed out of every error message before it reaches a log.

## Run it

```
node /path/to/moss/bin/moss.js src/main.moss
```

With Docker:

```
docker build -t repowatch .
docker run -e GITHUB_TOKEN=... -e BOT_TOKEN=... -v repowatch:/data repowatch
```

## Tests

55 checks in `test/`, run with `moss test test`. They cover the snapshot and diff engine, the fork
deletion diff, the feed mapping, the message text, the date arithmetic, the destination rules and the
state round trip.

`fake/server.moss` is a fake GitHub and a fake Telegram written in moss. The CI run starts it, primes
the bot against one world, swaps to a second world where someone starred, someone forked, a fork was
deleted and a follower left, runs a second cycle, and checks that exactly those four changes were
posted. A third run starts with no destination and is added to a fake group, and the run checks that it
saved that group and said hello in it.

## Cost

The store bot measured 71MB of memory and 0.04% of a vCPU while polling; this one polls less often and
does more work per cycle. On Railway that is about $0.75 a month, which is inside the free plan's $5.
