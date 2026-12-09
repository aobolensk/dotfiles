---
name: crpr
description: "Run the Claude Code built-in /code-review at max effort on a PR given by the user. Use for 'crpr <pr>' or 'review PR 123'. Claude Code only. Reports only; does not modify code or post comments."
disable-model-invocation: true
argument-hint: "<pr number, URL, or branch>"
---

# CRPR

Claude Code only: relies on the built-in `code-review` skill. In any other harness, say so and stop.

PR: $ARGUMENTS

1. If the PR above is empty, ask the user for it and stop. Never auto-detect.
2. Look for an earlier review of this PR among the sessions of the current directory, newest first. Only a
   `code-review` Skill call proves a review ran, and the current invocation has none yet, so it never matches itself:

   ```bash
   d=~/.claude/projects/$(pwd | sed 's/[^A-Za-z0-9]/-/g')
   a='<PR above>'; u=$(gh pr view "$a" --json url -q .url 2>/dev/null); n=${u##*/}
   for f in $(grep -l '"skill":"code-review"' "$d"/*.jsonl 2>/dev/null | xargs -r ls -t); do
     ts=$(jq -sre --arg a "$a" --arg n "${n:-$a}" '[.[] | select(.type=="assistant") | .timestamp as $t
       | .message.content | arrays | .[]
       | select(.type=="tool_use" and .name=="Skill" and .input.skill=="code-review") | .input.args
       | select(endswith(" " + $a) or endswith("/" + $n) or endswith(" " + $n)) | $t] | last // empty' "$f") && break
   done
   if [ -n "$ts" ]; then
     # Head commit date vs review start. The transcript does not record the reviewed head SHA.
     h=$(gh api graphql -f u="$u" -q '.data.resource.commits.nodes[0].commit.committedDate' -f query='
       query($u:URI!){resource(url:$u){...on PullRequest{commits(last:1){nodes{commit{committedDate}}}}}}' 2>/dev/null)
     echo "$f"; echo "reviewed ${ts%%T*}"
     if [ -z "$h" ]; then echo unknown; elif [[ $h > ${ts%.*}Z ]]; then echo changed; else echo unchanged; fi
   fi
   ```

3. If a session matched, ask via `AskUserQuestion` with the review date and whether the PR changed since. Options:
   "Show previous review" and "Re-review". Mark "Show previous review" as Recommended when unchanged, otherwise
   mark "Re-review". If nothing matched, go to step 5.
4. On "Show previous review", invoke `find-conversation` via the Skill tool and run only its step 4 on the matched
   session, since it is already identified. Present the final review results from it again, then stop. Do not run
   `code-review`.
5. Invoke the `code-review` skill via the Skill tool with args `xhigh <PR above>`.

## Do NOT

- Do not pass `--fix` or `--comment`, and do not stage, commit, push, or post comments.
