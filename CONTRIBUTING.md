# Contributing to Xoria

Thanks for helping. Xoria is playable and in early access, but the design still moves; open an issue before starting anything large.

## Before you start

- Read [`AGENTS.md`](AGENTS.md) for where things live and how the tracks split the folders.
- The design is in [`docs/design/`](docs/design/). Each fact lives in one file; change it there, not in a copy.
- Pick or open an issue. Work is labelled by track (`track: game`, `track: computer`, `track: graphics`, `track: audio`), priority (`P1` to `P3`) and play mode milestone.

## Making a change

1. Fork the repository and branch from `main`. Name the branch after the issue, such as `game/123-short-name`.
2. Keep pull requests small and focused on one issue. A larger feature goes in as a stack of small pull requests, merged bottom up.
3. Add or update GUT tests for every behaviour change, and run them headless:

   ```sh
   godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json
   ```

4. Follow the GDScript style guide of the Godot docs: static types, `snake_case` names, and no warnings in the editor.
5. Fill in the pull request template. Say what is done, what is left, and what was only checked by hand. Link the issue with `Closes #123`.

CI runs the tests and builds the web and phone versions on every pull request; one that only changes documents skips them. Pull requests that can change what the game shows also get screenshot tests, posted as a comment ([`tests/visual/README.md`](tests/visual/README.md)). All checks must pass before a merge.

## Art, sound and story

Game content is all rights reserved and has strict rules about where it may come from (see [`LICENSING.md`](LICENSING.md)). Please do not send art, sound or story text in a pull request without talking to the maintainers in an issue first. Every new asset needs a line in the asset record.

## Licence of contributions

By opening a pull request you agree to the terms in the Contributions section of [`LICENSING.md`](LICENSING.md).

## Conduct

Be kind and assume good faith. Harassment or personal attacks lead to removal from the project.
