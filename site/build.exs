# Builds the documentation site in docs/ (served by GitHub Pages):
#
#     mix run site/build.exs
#
# The examples are small projects written to a temporary folder and read by
# depwatch itself, and the help text is the command's own, so the page cannot
# drift from the code. Nothing goes online: the latest versions are made up.
#
# The styles are not here: the page links to https://github.com/andimon/wikidoc.

defmodule Depwatch.Site do
  alias Depwatch.{CLI, Report}

  @out "docs"
  @repo "https://github.com/andimon/depwatch"
  @style "https://andimon.github.io/wikidoc/wiki.css"

  # ------------------------------------------------------------------ examples

  # {anchor, title, text (HTML), files}
  def examples do
    [
      {"elixir", "Elixir",
       ~s{Reads every <code>deps</code> list in <code>mix.exs</code>, with exact versions from <code>mix.lock</code>. Latest versions come from <a href="https://hex.pm">hex.pm</a>. A dependency from GitHub is compared by its <code>tag</code> with the repository's latest release. <code>path</code> and umbrella dependencies are left out, and a <code>git</code> dependency from anywhere but GitHub is listed as <em>check failed</em>.},
       [
         {"mix.exs",
          """
          defp deps do
            [
              {:jason, "~> 1.4"},
              {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
              {:daisyui, github: "saadeghi/daisyui", tag: "v5.5.20", app: false},
              {:shared, path: "../shared"}
            ]
          end
          """},
         {"mix.lock",
          """
          %{
            "jason": {:hex, :jason, "1.4.1", "...", [:mix], [], "hexpm", "..."},
          }
          """}
       ]},
      {"node", "Node.js",
       ~s{Reads <code>dependencies</code> and <code>devDependencies</code> in <code>package.json</code>, with exact versions from <code>package-lock.json</code>. Latest versions come from <a href="https://www.npmjs.com">npm</a>. <code>file:</code>, <code>workspace:</code>, git and alias entries are left out.},
       [
         {"package.json",
          """
          {
            "dependencies": { "express": "^4.18.0", "shared": "file:../shared" },
            "devDependencies": { "typescript": "~5.4.0" }
          }
          """},
         {"package-lock.json",
          """
          {
            "packages": {
              "node_modules/express": { "version": "4.19.2" }
            }
          }
          """}
       ]},
      {"python", "Python",
       ~s{Reads the <code>dependencies</code> of <code>[project]</code> in <code>pyproject.toml</code>, and <code>requirements.txt</code>, with exact versions from <code>uv.lock</code> or <code>poetry.lock</code>. Latest versions come from <a href="https://pypi.org">PyPI</a>. Optional dependencies, dependency groups and the older <code>[tool.poetry.dependencies]</code> are not read.},
       [
         {"pyproject.toml",
          """
          [project]
          name = "sample"
          dependencies = [
            "uvicorn[standard]>=0.30",
            "httpx",
          ]
          """},
         {"uv.lock",
          """
          [[package]]
          name = "httpx"
          version = "0.27.0"
          """},
         {"requirements.txt",
          """
          Django==5.0.1
          """}
       ]},
      {"rust", "Rust",
       ~s{Reads the normal, dev, build and workspace dependencies in <code>Cargo.toml</code>, with exact versions from <code>Cargo.lock</code>. Latest versions come from <a href="https://crates.io">crates.io</a>. <code>path</code> and <code>git</code> dependencies are left out, and so are <code>workspace = true</code> entries: they are read where the workspace declares them.},
       [
         {"Cargo.toml",
          """
          [dependencies]
          serde = { version = "1.0", features = ["derive"] }
          shared = { path = "../shared" }

          [dev-dependencies]
          tempfile = "3.10"
          """},
         {"Cargo.lock",
          """
          [[package]]
          name = "serde"
          version = "1.0.200"
          """}
       ]},
      {"go", "Go",
       ~s{Reads the requirements in <code>go.mod</code>, without the ones marked <code>// indirect</code>. Latest versions come from the <a href="https://proxy.golang.org">Go module proxy</a>. In Go, a new major version is a new module path (<code>.../v2</code>), so depwatch only finds updates within the major version in use.},
       [
         {"go.mod",
          """
          module example.com/sample

          go 1.22

          require (
          \tgithub.com/go-chi/chi/v5 v5.0.10
          \tgolang.org/x/sys v0.1.0 // indirect
          )
          """}
       ]}
    ]
  end

  defp language_rows do
    rows = [
      {"Elixir", [], "elixir", [{"elixir", "mix.exs"}]},
      {"Erlang/OTP", [], "erl", []},
      {"Node.js", ~w(.nvmrc .node-version), "node", [{"engines", "package.json"}]},
      {"Python", ~w(.python-version), "python3", [{"requires-python", "pyproject.toml"}]},
      {"Rust", ~w(rust-toolchain.toml), "rustc", [{"rust-version", "Cargo.toml"}]},
      {"Go", [{"toolchain", "go.mod"}], "go", [{"go", "go.mod"}]}
    ]

    places = fn
      [] ->
        "-"

      list ->
        Enum.map_join(list, ", ", fn
          {key, file} -> "<code>#{key}</code> in <code>#{file}</code>"
          file -> "<code>#{file}</code>"
        end)
    end

    for {name, exact, program, minimum} <- rows,
        do: [name, places.(exact), "<code>#{program}</code>", places.(minimum)]
  end

  # The list of ecosystems: a row for every example above.
  defp overview do
    about = %{
      "elixir" => {~w(mix.exs mix.lock), "hex.pm, and GitHub releases"},
      "node" => {~w(package.json package-lock.json), "npm"},
      "python" => {~w(pyproject.toml requirements.txt uv.lock poetry.lock), "PyPI"},
      "rust" => {~w(Cargo.toml Cargo.lock), "crates.io"},
      "go" => {~w(go.mod), "the Go module proxy"}
    }

    for {anchor, title, _, _} <- examples() do
      {files, registry} = Map.fetch!(about, anchor)
      files = Enum.map_join(files, ", ", &"<code>#{&1}</code>")
      [~s(<a href="##{anchor}">#{title}</a>), files, registry]
    end
  end

  # The worked example of the Contributing section: PHP, which depwatch does not
  # support. Both parts are compiled and run by php_rows/0 and check_php_registry/0.
  @php_module ~S'''
  defmodule Depwatch.Ecosystem.Php do
    @moduledoc "Reads `composer.json`, with exact versions from `composer.lock`."
    @behaviour Depwatch.Ecosystem

    alias Depwatch.{Dependency, Language}

    @impl true
    def manifest, do: "composer.json"

    @impl true
    def dependencies(dir) do
      package = dir |> Path.join(manifest()) |> File.read!() |> JSON.decode!()
      lock = read_lock(Path.join(dir, "composer.lock"))

      for section <- ["require", "require-dev"],
          {name, spec} <- Map.get(package, section, %{}),
          # Skips "php" and "ext-json": packages are always "vendor/name".
          String.contains?(name, "/") do
        %Dependency{
          name: name,
          source: :packagist,
          current: lock[name] || base(spec),
          manifest: manifest()
        }
      end
    end

    @impl true
    def languages(dir) do
      package = dir |> Path.join(manifest()) |> File.read!() |> JSON.decode!()

      [
        Language.find(dir, "php",
          files: [".php-version"],
          minimum: {manifest(), package["require"]["php"]},
          commands: [{"php", ["--version"]}]
        )
      ]
    end

    defp read_lock(path) do
      case File.read(path) do
        {:ok, source} ->
          lock = JSON.decode!(source)

          for section <- ["packages", "packages-dev"],
              %{"name" => name, "version" => version} <- Map.get(lock, section, []),
              into: %{},
              do: {name, version}

        {:error, _} ->
          %{}
      end
    end

    defp base(spec) do
      case Regex.run(~r/\d+(\.\d+)*/, spec) do
        [version | _] -> version
        nil -> nil
      end
    end
  end
  '''

  @php_registry ~S'''
  def latest(:packagist, name, get) do
    with {:ok, body} <- get.("https://repo.packagist.org/p2/#{name}.json"),
         do: found(get_in(body, ["packages", name, Access.at(0), "version"]))
  end
  '''

  @php_files [
    {"composer.json",
     """
     {
       "require": { "php": ">=8.2", "monolog/monolog": "^3.0" },
       "require-dev": { "phpunit/phpunit": "^11.0" }
     }
     """},
    {"composer.lock",
     """
     {
       "packages": [{ "name": "monolog/monolog", "version": "3.5.0" }]
     }
     """}
  ]

  # Fails the build when the example does not have the whole behaviour.
  defp php_rows do
    [{module, _}] = Code.compile_string(@php_module)

    for {name, arity} <- Depwatch.Ecosystem.behaviour_info(:callbacks),
        do: true = function_exported?(module, name, arity)

    {languages, dependencies} =
      in_project(@php_files, &{module.languages(&1), module.dependencies(&1)})

    [%{current: "8.2", basis: :minimum}] = languages

    for d <- languages ++ dependencies,
        do: ["<code>#{esc(d.name)}</code>", esc(d.current), esc(Path.basename(d.manifest))]
  end

  # Fails the build when the registry example stops working.
  defp check_php_registry do
    [{module, _}] =
      Code.compile_string("""
      defmodule Depwatch.Site.PhpRegistry do
        #{@php_registry}
        defp found(nil), do: {:error, "no stable version"}
        defp found(version), do: {:ok, version}
      end
      """)

    get = fn "https://repo.packagist.org/p2/a/b.json" ->
      {:ok, %{"packages" => %{"a/b" => [%{"version" => "2.0.0"}, %{"version" => "1.0.0"}]}}}
    end

    {:ok, "2.0.0"} = module.latest(:packagist, "a/b", get)
  end

  # Stands in for the registries: only the report example uses these.
  defp latest(:github, "saadeghi/daisyui"), do: {:ok, "v5.5.20"}
  defp latest(:hex, "jason"), do: {:ok, "1.4.4"}
  defp latest(:hex, "credo"), do: {:ok, "1.8.0"}
  defp latest(:npm, "express"), do: {:ok, "5.1.0"}
  defp latest(:npm, "typescript"), do: {:error, "HTTP 503"}

  # Stands in for endoflife.date, with made-up releases: {line, latest, end of support, ended?}.
  defp releases(name) do
    lines = %{
      "elixir" => [{"1.20", "1.20.5", nil, false}, {"1.18", "1.18.6", nil, false}],
      "erlang" => [{"29", "29.2.1", nil, false}, {"27", "27.3.4", "2027-05-20", false}],
      "nodejs" => [{"26", "26.15.1", nil, false}, {"18", "18.20.8", "2025-04-30", true}]
    }

    {:ok,
     for {line, latest, day, ended} <- Map.fetch!(lines, name) do
       %{"name" => line, "latest" => %{"name" => latest}, "eolFrom" => day, "isEol" => ended}
     end}
  end

  # Writes the files to a temporary folder, for `fun` to read.
  defp in_project(files, fun) do
    dir = Path.join(System.tmp_dir!(), "depwatch-site-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)

    try do
      for {name, content} <- files do
        path = Path.join(dir, name)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, content)
      end

      fun.(dir)
    after
      File.rm_rf!(dir)
    end
  end

  # An Elixir app with a Node.js project in assets/.
  defp report(format) do
    [{_, _, _, elixir}, {_, _, _, node} | _] = examples()
    files = elixir ++ for {name, content} <- node, do: {"assets/" <> name, content}
    files = files ++ [{".tool-versions", "elixir 1.18.1-otp-27\nerlang 27.3.4\n"}]
    files = files ++ [{"assets/.nvmrc", "18.20.0\n"}]

    {languages, dependencies} =
      in_project(files, fn dir ->
        {Depwatch.check_languages(dir, &releases/1, fn _ -> nil end),
         Depwatch.check(dir, fn s, n -> latest(s, n) end)}
      end)

    # A fixed time, so the page only changes when depwatch does.
    [{"/home/me/code/shop", languages, dependencies}]
    |> Report.render(format)
    |> String.replace(~r/\d{4}-\d\d-\d\dT[\d:]+Z/, "2026-01-05T08:00:00Z")
  end

  # The command's own help text.
  defp help do
    {:ok, io} = StringIO.open("")
    leader = Process.group_leader()
    Process.group_leader(self(), io)

    try do
      CLI.main(["--help"])
    after
      Process.group_leader(self(), leader)
    end

    {:ok, {_, text}} = StringIO.close(io)
    text
  end

  # ------------------------------------------------------------------ html

  defp esc(text) do
    text
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end

  defp code(text), do: ~s(<pre><code>#{esc(String.trim_trailing(text))}</code></pre>)

  defp file(name, content), do: ~s(<p class="file">#{esc(name)}</p>\n#{code(content)})

  defp note(kind, html),
    do: ~s(<div class="box #{String.downcase(kind)}"><strong>#{kind}:</strong> #{html}</div>)

  # Cells are HTML.
  defp table(head, rows) do
    row = fn cells, tag -> "<tr>#{Enum.map_join(cells, &"<#{tag}>#{&1}</#{tag}>")}</tr>" end

    """
    <div class="scroll"><table class="wikitable">
    #{row.(head, "th")}
    #{Enum.map_join(rows, "\n", &row.(&1, "td"))}
    </table></div>
    """
  end

  defp example({anchor, title, text, files}, n) do
    rows =
      for d <- in_project(files, &Depwatch.scan/1),
          do: ["<code>#{esc(d.name)}</code>", esc(d.current || "?"), esc(d.manifest)]

    """
    <h3 id="#{anchor}"><span class="num">3.#{n}</span> #{title}</h3>
    <p>#{text}</p>
    #{Enum.map_join(files, "\n", fn {name, content} -> file(name, content) end)}
    <p>depwatch reads:</p>
    #{table(["Dependency", "Current", "Declared in"], rows)}
    """
  end

  # The Markdown report's tables as HTML.
  defp rendered(markdown) do
    for "|" <> _ = block <- String.split(markdown, "\n\n"), into: "" do
      [head, _rule | rows] =
        for line <- String.split(block, "\n", trim: true) do
          line
          |> String.trim("|")
          |> String.split("|")
          |> Enum.map(&(&1 |> String.trim() |> esc()))
        end

      table(head, rows)
    end
  end

  # The JSON report's first language and first dependency, indented, with keys in a fixed order.
  defp json_example do
    %{"checked_at" => time, "projects" => [project]} = JSON.decode!(report(:json))
    language = Enum.find(project["languages"], &(&1["name"] == "elixir"))
    dependency = Enum.find(project["dependencies"], &(&1["name"] == "jason"))

    language_keys =
      ~w(name current basis manifest latest latest_supported supported support_ends status error)

    dependency_keys = ~w(name source current latest manifest status error)

    # A key that is not shown here would be a mistake in the guide.
    [] = Map.keys(language) -- language_keys
    [] = Map.keys(dependency) -- dependency_keys

    """
    {
      "checked_at": #{JSON.encode!(time)},
      "projects": [
        {
          "project": #{JSON.encode!(project["project"])},
          "languages": [
            {
    #{json_fields(language, language_keys)}
            }
          ],
          "dependencies": [
            {
    #{json_fields(dependency, dependency_keys)}
            }
          ]
        }
      ]
    }
    """
  end

  defp json_fields(map, keys) do
    Enum.map_join(keys, ",\n", fn key ->
      ~s(          "#{key}": #{JSON.encode!(Map.fetch!(map, key))})
    end)
  end

  # ------------------------------------------------------------------ page

  def page do
    examples = Enum.with_index(examples(), 1)
    markdown = report(:markdown)

    toc_ecosystems =
      Enum.map_join(examples, "\n", fn {{anchor, title, _, _}, n} ->
        ~s(<li><a href="##{anchor}"><span class="num">3.#{n}</span> #{title}</a></li>)
      end)

    """
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <title>depwatch - report outdated dependencies</title>
      <meta name="description" content="depwatch lists the languages and direct dependencies of your projects and says which are outdated, once or on a schedule.">
      <link rel="stylesheet" href="#{@style}">
    </head>
    <body class="wiki">
    <div class="topbar"><a href="./" class="brand">depwatch</a><nav><a href="#installation">Installation</a><a href="#usage">Usage</a><a href="#ecosystems">Ecosystems</a><a href="#contributing">Contributing</a><a href="#{@repo}">GitHub</a></nav></div>
    <main class="doc">
    <h1>depwatch</h1>
    <p class="sub">From the depwatch documentation</p>
    <div class="related"><strong>Related articles</strong><ul>
      <li><a href="https://hexdocs.pm/mix/Mix.Tasks.Escript.Build.html">mix escript.build</a></li>
      <li><a href="https://wiki.archlinux.org/title/Systemd/User">systemd user services</a></li>
      <li><a href="https://semver.org">Semantic Versioning</a></li>
    </ul></div>
    <p><strong>depwatch</strong> is a command that lists the languages and direct dependencies of your projects and says which are outdated, once or on a schedule. It reads projects written in several languages (<a href="#ecosystems">see the list</a>) and writes one report for all of them, in Markdown or JSON. Is yours missing? <a href="#contributing">Contribute support for it</a>.</p>
    <p>Project files are only read, never run or changed, so it is safe to point it at code you do not trust. The only programs it may run are your own installed languages, to <a href="#languages">ask their version</a>. It has no third-party dependencies of its own.</p>

    <div class="toc"><strong>Contents</strong><ol>
      <li><a href="#installation"><span class="num">1</span> Installation</a></li>
      <li><a href="#usage"><span class="num">2</span> Usage</a><ol>
        <li><a href="#check"><span class="num">2.1</span> Checking once</a></li>
        <li><a href="#watch"><span class="num">2.2</span> Checking on a schedule</a></li>
        <li><a href="#options"><span class="num">2.3</span> Options</a></li>
        <li><a href="#github-token"><span class="num">2.4</span> GitHub token</a></li></ol></li>
      <li><a href="#ecosystems"><span class="num">3</span> Ecosystems</a><ol>
    #{toc_ecosystems}
      </ol></li>
      <li><a href="#languages"><span class="num">4</span> Language versions</a></li>
      <li><a href="#report"><span class="num">5</span> Report</a><ol>
        <li><a href="#markdown"><span class="num">5.1</span> Markdown</a></li>
        <li><a href="#statuses"><span class="num">5.2</span> Statuses</a></li>
        <li><a href="#json"><span class="num">5.3</span> JSON</a></li></ol></li>
      <li><a href="#background"><span class="num">6</span> Running in the background</a></li>
      <li><a href="#limits"><span class="num">7</span> Limits</a></li>
      <li><a href="#development"><span class="num">8</span> Development</a></li>
      <li><a href="#contributing"><span class="num">9</span> Contributing</a><ol>
        <li><a href="#new-module"><span class="num">9.1</span> Read the project</a></li>
        <li><a href="#new-registry"><span class="num">9.2</span> Ask the registry</a></li>
        <li><a href="#new-finish"><span class="num">9.3</span> Test and document it</a></li></ol></li>
      <li><a href="#troubleshooting"><span class="num">10</span> Troubleshooting</a></li>
      <li><a href="#see-also"><span class="num">11</span> See also</a></li>
    </ol></div>

    <h2 id="installation"><span class="num">1</span> Installation</h2>
    <p>depwatch needs Elixir 1.18 and Erlang/OTP 27, or newer. Build it from source and put it on your <code>PATH</code>:</p>
    #{code("$ git clone #{@repo}.git\n$ cd depwatch\n$ mix escript.build\n$ install -D -m 0755 depwatch ~/.local/bin/depwatch")}
    #{note("Note", "The built file needs Erlang to run: the version that built it, or a newer one.")}

    <h2 id="usage"><span class="num">2</span> Usage</h2>
    <h3 id="check"><span class="num">2.1</span> Checking once</h3>
    <p>Give <code>check</code> one or more project folders, or none for the current one. The report is printed:</p>
    #{code("$ depwatch check ~/code/app ~/code/lib")}
    <p>Manifests are found in the folder and up to three folders below it, so a project with a frontend in <code>assets/</code> needs only one path. These folders are skipped: <code>deps</code>, <code>_build</code>, <code>node_modules</code>, <code>target</code>, <code>vendor</code>, <code>.git</code>, <code>.venv</code>, <code>venv</code>, <code>tmp</code>, and symbolic links.</p>
    #{note("Note", "<code>check</code> exits with 0 even when something is outdated. To make a script or CI job fail on it, read the <a href=\"#json\">JSON report</a>.")}

    <h3 id="watch"><span class="num">2.2</span> Checking on a schedule</h3>
    <p><code>watch</code> checks now, then again after every interval, until it is stopped. By default that is once a day:</p>
    #{code("$ depwatch watch ~/code/app\n$ depwatch watch --interval 12h --output report.md ~/code/app")}
    <p>A check that fails, for example because the disk is full, is reported and does not stop the next one. To keep it running after the terminal closes, see <a href="#background">Running in the background</a>.</p>

    <h3 id="options"><span class="num">2.3</span> Options</h3>
    #{table(["Option", "Default", "Meaning"], [["<code>-i</code>, <code>--interval</code>", "<code>1d</code>", "Time between checks in <code>watch</code>: a whole number of minutes (<code>30m</code>), hours (<code>12h</code>) or days (<code>7d</code>), at most <code>30d</code>"], ["<code>-o</code>, <code>--output</code>", "none", "Also write the report to this file, replacing the last one. Its folder must exist."], ["<code>-f</code>, <code>--format</code>", "<code>markdown</code>", "<code>markdown</code> or <code>json</code>"], ["<code>-h</code>, <code>--help</code>", "", "Show the help"]])}
    <p>The help, from <code>depwatch --help</code>:</p>
    #{code(help())}

    <h3 id="github-token"><span class="num">2.4</span> GitHub token</h3>
    <p>GitHub limits anonymous requests, which matters only for projects with many dependencies from GitHub. Set <code>GITHUB_TOKEN</code> to raise the limit:</p>
    #{code("$ GITHUB_TOKEN=$(gh auth token) depwatch check ~/code/app")}
    <p>The token is only ever sent to <code>api.github.com</code>.</p>

    <h2 id="ecosystems"><span class="num">3</span> Ecosystems</h2>
    <p>depwatch supports these kinds of project. To add another, see <a href="#contributing">Contributing</a>.</p>
    #{table(["Ecosystem", "Reads", "Latest version from"], overview())}
    <p>Each example below shows a project's files and what depwatch itself reads from them. The exact version comes from the lockfile; without one, it is the version written in the manifest.</p>
    #{Enum.map_join(examples, "\n", fn {e, n} -> example(e, n) end)}

    <h2 id="languages"><span class="num">4</span> Language versions</h2>
    <p>For every kind of project above, depwatch also reports the version of the language itself, and whether that version still gets fixes. The latest versions and support dates come from <a href="https://endoflife.date">endoflife.date</a>, which is only sent the name of the language.</p>
    <p>No version manager is needed: it does not matter how a language was installed. depwatch uses the first of these it finds:</p>
    <ol>
      <li>The <strong>exact</strong> version named in the project's files, or in those of a folder above it.</li>
      <li>The version <strong>installed</strong> on the machine that runs depwatch, shown as <em>installed here</em>. The project may run on another one elsewhere, such as on a server.</li>
      <li>The <strong>minimum</strong> version the project allows, shown as <em>minimum version</em>.</li>
    </ol>
    #{table(["Language", "Exact version", "Installed version", "Minimum version"], language_rows())}
    <p>An exact version is also read from a <code>.tool-versions</code> file, if the project has one, for every language in the table. The nearest file wins; files in your home folder are not read, since they hold your own defaults. A name without a number, such as <code>lts/*</code> or <code>stable</code>, does not say which version it is, so the installed one is used.</p>
    #{note("Note", "depwatch asks the installed programs from the root folder of the machine, never from the project's. Some of them would otherwise let the project choose what is run or downloaded.")}

    <h2 id="report"><span class="num">5</span> Report</h2>
    <p>The report below is for the Elixir example above with the Node.js one in its <code>assets/</code> folder. The latest versions in it are made up.</p>
    <h3 id="markdown"><span class="num">5.1</span> Markdown</h3>
    <p>Every project gets a table of its languages, a count, and a table of its dependencies with the outdated ones first:</p>
    #{code(markdown)}
    <p>Where Markdown is rendered, the tables look like this:</p>
    #{rendered(markdown)}

    <h3 id="statuses"><span class="num">5.2</span> Statuses</h3>
    #{table(["Markdown", "JSON", "Meaning"], [["major update", "<code>major</code>", "The first number of the version changed: expect breaking changes"], ["minor update", "<code>minor</code>", "The second number changed"], ["patch update", "<code>patch</code>", "A later number changed, or a pre-release became final"], ["up to date", "<code>current</code>", "The current version is the latest one, or newer"], ["cannot compare", "<code>unknown</code>", "No version is known, such as <code>*</code> without a lockfile, or it does not start with a number"], ["minimum version", "see <code>basis</code>", "Languages only: the oldest version the project allows, so being older than the latest is not a problem in itself"], ["check failed: <em>reason</em>", "<code>error</code>", "The registry gave no answer; <code>error</code> holds the reason"]])}

    <h3 id="json"><span class="num">5.3</span> JSON</h3>
    <p>With <code>--format json</code> the same report is one line of JSON. Here it is indented, with one language and one dependency only:</p>
    #{code(json_example())}
    <p>For a language, <code>basis</code> says where its version comes from: <code>exact</code>, <code>installed</code> or <code>minimum</code>, as in <a href="#languages">Language versions</a>. <code>latest_supported</code> is the newest fix for the version line in use. For a dependency, <code>source</code> is the registry asked: <code>hex</code>, <code>npm</code>, <code>pypi</code>, <code>crates</code>, <code>go</code>, <code>github</code>, or <code>git</code> for other git hosts. For example, to fail when there is a major update, with <a href="https://jqlang.org">jq</a>:</p>
    #{code(~S"""
    $ depwatch check --format json ~/code/app |
        jq -e '[.projects[].dependencies[] | select(.status == "major")] | length == 0'
    """)}

    <h2 id="background"><span class="num">6</span> Running in the background</h2>
    <p><a href="#{@repo}/blob/main/contrib/depwatch.service"><code>contrib/depwatch.service</code></a> is a systemd user service that keeps <code>watch</code> running. Edit the project paths in it, and the Erlang version if you use asdf, then:</p>
    #{code("$ mkdir -p ~/.config/systemd/user ~/.local/state/depwatch\n$ cp contrib/depwatch.service ~/.config/systemd/user/\n$ systemctl --user enable --now depwatch")}
    <p>The report is written to <code>~/.local/state/depwatch/report.md</code>. To see what the service is doing:</p>
    #{code("$ systemctl --user status depwatch\n$ journalctl --user -u depwatch")}
    #{note("Tip", "A user service starts when you log in and stops when you log out. To keep it running without a login, such as on a server, run <code>loginctl enable-linger</code>.")}

    <h2 id="limits"><span class="num">7</span> Limits</h2>
    <ul>
      <li>Language versions are read from the files <a href="#languages">listed above</a>, not from Dockerfiles or CI settings.</li>
      <li>Only direct dependencies are listed, not the dependencies of dependencies.</li>
      <li>Private registries are not supported.</li>
      <li>Security advisories are not checked: up to date does not mean free of known vulnerabilities.</li>
      <li>depwatch only reports. It never changes a project.</li>
    </ul>

    <h2 id="development"><span class="num">8</span> Development</h2>
    #{code("$ git clone #{@repo}.git\n$ cd depwatch\n$ mix format --check-formatted\n$ mix compile --warnings-as-errors\n$ mix test\n$ mix run site/build.exs   # rebuilds this page in docs/")}

    <h2 id="contributing"><span class="num">9</span> Contributing</h2>
    <p>Fixes and support for more kinds of project are welcome, as a pull request on <a href="#{@repo}">GitHub</a>. For a problem or an idea, open an <a href="#{@repo}/issues">issue</a>.</p>
    <p>Supporting another kind of project takes two things: a module with the <code>Depwatch.Ecosystem</code> behaviour, which reads its files, and a function that asks its registry for the latest version. The report, the schedule and the version comparison then work without changes. The example below adds PHP, which depwatch does not support yet.</p>
    #{note("Warning", "Project files are untrusted input. Parse them as text or data: never run or evaluate them, and never turn their contents into atoms.")}

    <h3 id="new-module"><span class="num">9.1</span> Read the project</h3>
    <p>Add a module in <a href="#{@repo}/tree/main/lib/depwatch/ecosystem"><code>lib/depwatch/ecosystem/</code></a> with the <a href="#{@repo}/blob/main/lib/depwatch/ecosystem.ex"><code>Depwatch.Ecosystem</code></a> behaviour. It has three functions, and the compiler warns when one is missing:</p>
    <ul>
      <li><code>manifest/0</code> returns the name of the file that marks such a project, or a list of names.</li>
      <li><code>dependencies/1</code> gets a folder that has that file, and returns a <code>Depwatch.Dependency</code> for each direct dependency, with its <code>name</code>, <code>source</code>, <code>current</code> version and <code>manifest</code>. Leave out what the registry cannot answer for, such as local paths. Take the exact version from the lockfile if there is one; <code>nil</code> means it is not known.</li>
      <li><code>languages/1</code> gets the same folder and returns the languages the project is written in. <code>Depwatch.Language.find/3</code> does the work: give it the name on <a href="https://endoflife.date">endoflife.date</a>, any version files, the minimum version and the command that prints the installed one.</li>
    </ul>
    #{file("lib/depwatch/ecosystem/php.ex", @php_module)}
    <p>Then add the module to <code>@ecosystems</code> in <a href="#{@repo}/blob/main/lib/depwatch.ex"><code>lib/depwatch.ex</code></a>. If its tools download packages into the project folder, add that folder to <code>@skip</code> there too. For this project:</p>
    #{Enum.map_join(@php_files, "\n", fn {name, content} -> file(name, content) end)}
    <p>the module reads:</p>
    #{table(["Dependency", "Current", "Found in"], php_rows())}

    <h3 id="new-registry"><span class="num">9.2</span> Ask the registry</h3>
    <p>Add a <code>latest/3</code> clause for the new <code>source</code> to <a href="#{@repo}/blob/main/lib/depwatch/registry.ex"><code>lib/depwatch/registry.ex</code></a>, next to the others. <code>get</code> fetches an address and decodes its JSON; <code>found/1</code> handles a missing version. Return the latest <em>stable</em> version:</p>
    #{file("lib/depwatch/registry.ex", @php_registry)}
    <p>If the registry is one depwatch already asks, use its <code>source</code> and skip this step.</p>

    <h3 id="new-finish"><span class="num">9.3</span> Test and document it</h3>
    <ol>
      <li>Add a test to <a href="#{@repo}/blob/main/test/depwatch_test.exs"><code>test/depwatch_test.exs</code></a> that writes a small project and checks what is read from it, like the ones there. Tests do not go online.</li>
      <li>Try it on a real project: <code>mix escript.build &amp;&amp; ./depwatch check ~/code/app</code>.</li>
      <li>Add an example to <code>examples</code> and rows to <code>overview</code> and <code>language_rows</code> in <a href="#{@repo}/blob/main/site/build.exs"><code>site/build.exs</code></a>, and run it to rebuild this page.</li>
      <li>Run the checks under <a href="#development">Development</a> and open a pull request.</li>
    </ol>

    <h2 id="troubleshooting"><span class="num">10</span> Troubleshooting</h2>
    <h3 id="http-403"><span class="num">10.1</span> check failed: HTTP 403 or HTTP 429</h3>
    <p>For a dependency from GitHub, this is usually the limit on anonymous requests. Set a <a href="#github-token">GitHub token</a>.</p>
    <h3 id="http-404"><span class="num">10.2</span> check failed: HTTP 404</h3>
    <p>The registry does not know the package: it is private, or its name is wrong. For a dependency from GitHub, the repository may be private or have tags but no releases.</p>
    <h3 id="wrong-version"><span class="num">10.3</span> A language shows the wrong version</h3>
    <p>If it says <em>installed here</em>, the project does not name its version: add one of the files under <a href="#languages">Language versions</a>. A systemd service may also find another installation than your terminal does, because it has its own <code>PATH</code>.</p>
    <h3 id="http-301"><span class="num">10.4</span> check failed: HTTP 301</h3>
    <p>The package or repository was renamed. depwatch does not follow redirects: use the new name in the manifest.</p>
    <h3 id="could-not-read"><span class="num">10.5</span> could not read a folder</h3>
    <p>A manifest or lockfile in that folder is not valid. The message goes to standard error, and the rest of the report is not affected.</p>

    <h2 id="see-also"><span class="num">11</span> See also</h2>
    <ul>
      <li><a href="#{@repo}">Source code</a> on GitHub</li>
      <li><a href="https://hexdocs.pm/hex/Mix.Tasks.Hex.Outdated.html">mix hex.outdated</a> and <a href="https://docs.npmjs.com/cli/commands/npm-outdated">npm outdated</a>, the package managers' own checks</li>
      <li><a href="https://docs.github.com/en/code-security/dependabot">Dependabot</a>, which opens pull requests for updates</li>
    </ul>
    </main>
    <footer class="foot">depwatch is released under the <a href="#{@repo}/blob/main/LICENSE">MIT license</a>. This page is generated by <a href="#{@repo}/blob/main/site/build.exs"><code>site/build.exs</code></a>.</footer>
    </body>
    </html>
    """
  end

  # ------------------------------------------------------------------ build

  def build do
    check_php_registry()
    File.mkdir_p!(@out)
    File.write!(Path.join(@out, "index.html"), page())
    File.write!(Path.join(@out, ".nojekyll"), "")
    IO.puts("Wrote #{@out}/index.html")
  end
end

Depwatch.Site.build()
