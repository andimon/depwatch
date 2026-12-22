# depwatch

Lists the direct dependencies of your projects and says which are outdated, once or on a schedule.

## Supported

| Ecosystem | Reads | Latest version from |
|---|---|---|
| Elixir | `mix.exs`, `mix.lock` | hex.pm, and GitHub releases for GitHub dependencies |
| Node.js | `package.json`, `package-lock.json` | npm |
| Python | `pyproject.toml`, `requirements.txt`, `uv.lock`, `poetry.lock` | PyPI |
| Rust | `Cargo.toml`, `Cargo.lock` | crates.io |
| Go | `go.mod` | the Go module proxy |

Manifests are found up to three folders deep. Project files are only read, never run.

## Install

Needs Elixir 1.18 or newer. There are no third-party dependencies.

```sh
git clone https://github.com/andimon/depwatch.git
cd depwatch
mix escript.build
install -m 0755 depwatch ~/.local/bin/
```

The built file runs on the Erlang version that built it, or a newer one.

## Use

```sh
depwatch check ~/code/app ~/code/lib        # once
depwatch watch ~/code/app                   # now, then every day
depwatch watch -i 12h -o report.md ~/code/app
depwatch check -f json ~/code/app
```

| Option | Meaning | Default |
|---|---|---|
| `-i`, `--interval` | Time between checks in `watch` mode: `m`, `h` or `d`, at most `30d` | `1d` |
| `-o`, `--output` | Also write the report to a file | none |
| `-f`, `--format` | `markdown` or `json` | `markdown` |

GitHub limits anonymous requests. Set `GITHUB_TOKEN` to raise the limit.

## Run in the background

`watch` stops when its terminal closes. To keep it running, use the systemd user service: edit the project paths and Erlang version in [contrib/depwatch.service](contrib/depwatch.service), then:

```sh
mkdir -p ~/.config/systemd/user ~/.local/state/depwatch
cp contrib/depwatch.service ~/.config/systemd/user/
systemctl --user enable --now depwatch
```

The report is written to `~/.local/state/depwatch/report.md`.

## Limits

- Only direct dependencies are listed.
- Without a lockfile, the version written in the manifest is compared.
- Private registries are not supported.
- Security advisories are not checked.

## Development

```sh
mix format --check-formatted
mix compile --warnings-as-errors
mix test
```
