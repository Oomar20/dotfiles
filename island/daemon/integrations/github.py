"""GitHub: pull requests waiting for your review, your open ones with CI
state, and your contribution count. Uses the `gh` CLI, so its login (and
token) stays with gh; islandd never reads it.
"""

import asyncio
import json

EVERY = 300

QUERY = """
query {
  viewer {
    login
    contributionsCollection {
      contributionCalendar {
        weeks { contributionDays { date contributionCount } }
      }
    }
  }
  review: search(query: "is:pr is:open archived:false review-requested:@me", type: ISSUE, first: 10) {
    issueCount
    nodes { ... on PullRequest { title url number updatedAt repository { nameWithOwner } author { login } } }
  }
  mine: search(query: "is:pr is:open archived:false author:@me", type: ISSUE, first: 10) {
    issueCount
    nodes {
      ... on PullRequest {
        title url number updatedAt isDraft reviewDecision
        repository { nameWithOwner }
        commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
      }
    }
  }
}
"""


class GitHub:
    def __init__(self, hub, log) -> None:
        self.hub = hub
        self.log = log

    async def refresh(self) -> None:
        try:
            proc = await asyncio.create_subprocess_exec(
                "gh", "api", "graphql", "-f", f"query={QUERY}",
                stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
            out, err = await asyncio.wait_for(proc.communicate(), 60)
        except FileNotFoundError:
            self.hub.publish("github", {"ok": False, "error": "gh is not installed"})
            return
        except asyncio.TimeoutError:
            self.hub.publish("github", {"ok": False, "error": "GitHub didn't answer"})
            return
        if proc.returncode != 0:
            msg = err.decode(errors="replace").strip().splitlines()
            self.hub.publish("github", {"ok": False, "error": msg[-1] if msg else "gh failed"})
            return
        d = json.loads(out)["data"]
        days = [day for w in d["viewer"]["contributionsCollection"]["contributionCalendar"]["weeks"] for day in w["contributionDays"]]
        days = days[-14:]

        def pr(n, ci=False):
            item = {
                "title": n["title"], "url": n["url"], "number": n["number"],
                "repo": n["repository"]["nameWithOwner"], "updated": n["updatedAt"],
            }
            if "author" in n and n["author"]:
                item["author"] = n["author"]["login"]
            if ci:
                commits = (n.get("commits") or {}).get("nodes") or []
                roll = commits[0]["commit"]["statusCheckRollup"] if commits else None
                item["ci"] = (roll or {}).get("state", "") or ""
                item["draft"] = n.get("isDraft", False)
                item["review"] = n.get("reviewDecision") or ""
            return item

        self.hub.publish("github", {
            "ok": True,
            "login": d["viewer"]["login"],
            "today": days[-1]["contributionCount"] if days else 0,
            "days": [{"date": x["date"], "count": x["contributionCount"]} for x in days],
            "reviewCount": d["review"]["issueCount"],
            "review": [pr(n) for n in d["review"]["nodes"] if n],
            "mineCount": d["mine"]["issueCount"],
            "mine": [pr(n, ci=True) for n in d["mine"]["nodes"] if n],
        })

    async def run(self) -> None:
        while True:
            try:
                await self.refresh()
            except Exception as e:
                self.log("github:", repr(e))
            await asyncio.sleep(EVERY)
