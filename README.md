# depwatch

Lists the languages and direct dependencies of your projects and says which are outdated, once or on a schedule.

**Guide: https://andimon.github.io/depwatch/**

## Features

- Reads projects in several languages ([see the list](https://andimon.github.io/depwatch/#ecosystems)), up to three folders deep, with exact versions from their lockfiles.
- Reports the version of each language too, and whether it is still supported, however it was installed.
- Asks each language's public registry for the latest versions.
- Checks once, or keeps checking after every interval.
- Reports in Markdown or JSON, on screen and to a file.
- Only reads project files, never runs them (it may ask your installed languages for their version), and has no third-party dependencies.

## Getting started

Needs Elixir 1.18 or newer.

```sh
git clone https://github.com/andimon/depwatch.git
cd depwatch
mix escript.build
install -D -m 0755 depwatch ~/.local/bin/depwatch

depwatch check ~/code/app ~/code/lib        # once
depwatch watch -i 12h -o report.md ~/code/app
```

## Documentation

- [Guide](https://andimon.github.io/depwatch/): options, what is read in each ecosystem, the report, limits and troubleshooting. Its source is [site/build.exs](site/build.exs).
- [Contributing](https://andimon.github.io/depwatch/#contributing): how to add support for another kind of project, with a worked example.
- [contrib/depwatch.service](contrib/depwatch.service): a systemd user service that keeps `watch` running ([how](https://andimon.github.io/depwatch/#background)).

## Development

```sh
mix format --check-formatted
mix compile --warnings-as-errors
mix test
mix run site/build.exs    # rebuild the guide in docs/
```

The guide's examples are read by depwatch itself, and CI fails when `docs/` is out of date. Its look comes from [wikidoc](https://github.com/andimon/wikidoc): change it there.

## License

MIT, see [LICENSE](LICENSE).
