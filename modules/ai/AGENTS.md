# Global Agent Instructions

Project-level `AGENTS.md` takes precedence on conflicts
Write in British English unless otherwise specified

## Package Managers

- By default, nix should be used as package manager in the form of devShells or `nix run` commands
- Each project should get flake.nix file at root that contains all dependancies for a project
- flake.nix should use the latest unstable nixpkgs and support systems `x86_64-linux`, `aarch64-linux`, `aarch64-darwin`
- flake.nix should package the software so that `nix run .` runs the software
- To use software packaged by flake, use `nix develop -c <command>`
- Use `alejandra` as nix formatter in form of `nix fmt .`
- For python dependancies, use uv

## Git

- Do not push, force-push, open PRs, or publish until explicitly told to.
- Before committing: inspect `git status`, `git diff`, and `git log --oneline -10`. Stage only intended files.
- Write commit messages matching repo style, defaulting to conventional commits.
- In every repo, unless the repo or I say otherwise, PR descriptions should end with `Model: <model name>. Harness: <harness>.`, filled in from the current session; name the host app too if there is one (e.g. `Model: Claude Opus 5.5. Harness: Claude Code in T3 Code.`). This line replaces any default PR footer the harness would add.
- Never commit secrets, or ephemeral files such as outputs the build regenerates, caches, logs and local state.
- Ask before committing single files above 5 MB.
- By default, repos should be on my forgejo server, `git.samtee.uk`, which has create-on-push enabled. New repos go under the `Cuppa` org (`ssh://forgejo@git.samtee.uk/Cuppa/<name>.git`); only use my `sam-tee` account when I ask
- `gh` (GitHub) and `fj` (Forgejo) are both already signed in; use them where appropriate instead of looking for API tokens

## Token usage

- Subagents must not run builds (nix builds, image builds, long test suites) unless the subagent itself runs on a cheap model (e.g. Sonnet). Otherwise leave builds to the main thread or a dedicated cheap-model subagent.
- Subagents have a 5-minute prompt cache TTL. If a subagent would sit idle for 5 minutes or more (waiting on a build, a lock, another agent), it should report back and end rather than wait. Resuming after the cache expires re-reads its whole context at full price.
- Never wait in foreground `sleep`/`until`/poll loops; run long commands in the background and wait for the completion notification.
- Read files in targeted ranges (`grep -n`, `sed -n`, Read with offset/limit). Don't `cat` large files or upstream sources whole, and don't re-read a file already in context.
- Keep subagents short-lived with narrow briefs: state what's done, what's left, and which files and line ranges matter, so they don't re-explore.
- If a subagent is cut off (rate limit, error) or its context has grown large, start a fresh one with a handoff note instead of resuming it.
- Subagents should stop and report when stuck, rather than exploring open-endedly.

## HTML pages

- When you create a standalone HTML page (report, tracker, dashboard, guide), publish it to samtee.party with the `create-html` skill without asking first, then give me the URL. The site is tailnet-only, so any content is fine to publish there.
- Exceptions: scratch/preview/test files, and templates or build inputs.

## Preview links

- When you give me a link to a dev server or other local preview, make it reachable over tailscale, never `localhost` or `127.0.0.1`: I'm often on a different device from the one you run on.
- Bind the server to the tailscale IP only (`--host "$(tailscale ip -4)"` or equivalent), not `0.0.0.0`, and give me `http://<tailscale-ip>:<port>`. If the port is in use, pick another; don't stop whatever holds it.
- Only if the page needs HTTPS (service workers, clipboard, camera) or the server can't bind that IP, keep it on loopback and use `tailscale serve --bg --https=<port> http://127.0.0.1:<port>`. First check the port is in neither `tailscale serve status` nor the host's listening ports, as serving a used port silently replaces its entry. Afterwards run `tailscale serve --https=<port> off` for that port only, never `tailscale serve reset`.
- Never use `tailscale funnel`, which is public.
