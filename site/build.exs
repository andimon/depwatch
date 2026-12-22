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

  # Stands in for the registries: only the report example uses these.
  defp latest(:github, "saadeghi/daisyui"), do: {:ok, "v5.5.20"}
  defp latest(:hex, "jason"), do: {:ok, "1.4.4"}
  defp latest(:hex, "credo"), do: {:ok, "1.8.0"}
  defp latest(:npm, "express"), do: {:ok, "5.1.0"}
  defp latest(:npm, "typescript"), do: {:error, "HTTP 503"}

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
    dependencies = in_project(files, &Depwatch.check(&1, fn s, n -> latest(s, n) end))

    # A fixed time, so the page only changes when depwatch does.
    [{"/home/me/code/shop", dependencies}]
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

  # The Markdown report's table as HTML.
  defp rendered(markdown) do
    [head, _rule | rows] =
      for "|" <> _ = line <- String.split(markdown, "\n") do
        line
        |> String.trim("|")
        |> String.split("|")
        |> Enum.map(&(&1 |> String.trim() |> esc()))
      end

    table(head, rows)
  end

  # The JSON report's first dependency, indented, with its keys in a fixed order.
  defp json_example do
    %{"checked_at" => time, "projects" => [project]} = JSON.decode!(report(:json))
    dependency = Enum.find(project["dependencies"], &(&1["name"] == "jason"))

    fields =
      Enum.map_join(~w(name source current latest manifest status error), ",\n", fn key ->
        ~s(          "#{key}": #{JSON.encode!(Map.fetch!(dependency, key))})
      end)

    """
    {
      "checked_at": #{JSON.encode!(time)},
      "projects": [
        {
          "project": #{JSON.encode!(project["project"])},
          "dependencies": [
            {
    #{fields}
            }
          ]
        }
      ]
    }
    """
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
      <meta name="description" content="depwatch lists the direct dependencies of Elixir, Node.js, Python, Rust and Go projects and says which are outdated, once or on a schedule.">
      <link rel="stylesheet" href="#{@style}">
    </head>
    <body class="wiki">
    <div class="topbar"><a href="./" class="brand">depwatch</a><nav><a href="#installation">Installation</a><a href="#usage">Usage</a><a href="#ecosystems">Ecosystems</a><a href="#{@repo}">GitHub</a></nav></div>
    <main class="doc">
    <h1>depwatch</h1>
    <p class="sub">From the depwatch documentation</p>
    <div class="related"><strong>Related articles</strong><ul>
      <li><a href="https://hexdocs.pm/mix/Mix.Tasks.Escript.Build.html">mix escript.build</a></li>
      <li><a href="https://wiki.archlinux.org/title/Systemd/User">systemd user services</a></li>
      <li><a href="https://semver.org">Semantic Versioning</a></li>
    </ul></div>
    <p><strong>depwatch</strong> is a command that lists the direct dependencies of your projects and says which are outdated, once or on a schedule. It reads Elixir, Node.js, Python, Rust and Go projects, and writes one report for all of them, in Markdown or JSON.</p>
    <p>Project files are only read, never run or changed, so it is safe to point it at code you do not trust. It has no third-party dependencies of its own.</p>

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
      <li><a href="#report"><span class="num">4</span> Report</a><ol>
        <li><a href="#markdown"><span class="num">4.1</span> Markdown</a></li>
        <li><a href="#statuses"><span class="num">4.2</span> Statuses</a></li>
        <li><a href="#json"><span class="num">4.3</span> JSON</a></li></ol></li>
      <li><a href="#background"><span class="num">5</span> Running in the background</a></li>
      <li><a href="#limits"><span class="num">6</span> Limits</a></li>
      <li><a href="#development"><span class="num">7</span> Development</a></li>
      <li><a href="#troubleshooting"><span class="num">8</span> Troubleshooting</a></li>
      <li><a href="#see-also"><span class="num">9</span> See also</a></li>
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
    <p>Each example below shows a project's files and what depwatch itself reads from them. The exact version comes from the lockfile; without one, it is the version written in the manifest.</p>
    #{Enum.map_join(examples, "\n", fn {e, n} -> example(e, n) end)}

    <h2 id="report"><span class="num">4</span> Report</h2>
    <p>The report below is for the Elixir example above with the Node.js one in its <code>assets/</code> folder. The latest versions in it are made up.</p>
    <h3 id="markdown"><span class="num">4.1</span> Markdown</h3>
    <p>Every project gets a heading, a count and a table, with the outdated dependencies first:</p>
    #{code(markdown)}
    <p>Where Markdown is rendered, the table looks like this:</p>
    #{rendered(markdown)}

    <h3 id="statuses"><span class="num">4.2</span> Statuses</h3>
    #{table(["Markdown", "JSON", "Meaning"], [["major update", "<code>major</code>", "The first number of the version changed: expect breaking changes"], ["minor update", "<code>minor</code>", "The second number changed"], ["patch update", "<code>patch</code>", "A later number changed, or a pre-release became final"], ["up to date", "<code>current</code>", "The current version is the latest one, or newer"], ["cannot compare", "<code>unknown</code>", "No version is known, such as <code>*</code> without a lockfile, or it does not start with a number"], ["check failed: <em>reason</em>", "<code>error</code>", "The registry gave no answer; <code>error</code> holds the reason"]])}

    <h3 id="json"><span class="num">4.3</span> JSON</h3>
    <p>With <code>--format json</code> the same report is one line of JSON. Here it is indented, with the first dependency only:</p>
    #{code(json_example())}
    <p><code>source</code> is the registry asked: <code>hex</code>, <code>npm</code>, <code>pypi</code>, <code>crates</code>, <code>go</code>, <code>github</code>, or <code>git</code> for other git hosts. For example, to fail when there is a major update, with <a href="https://jqlang.org">jq</a>:</p>
    #{code(~S"""
    $ depwatch check --format json ~/code/app |
        jq -e '[.projects[].dependencies[] | select(.status == "major")] | length == 0'
    """)}

    <h2 id="background"><span class="num">5</span> Running in the background</h2>
    <p><a href="#{@repo}/blob/main/contrib/depwatch.service"><code>contrib/depwatch.service</code></a> is a systemd user service that keeps <code>watch</code> running. Edit the project paths in it, and the Erlang version if you use asdf, then:</p>
    #{code("$ mkdir -p ~/.config/systemd/user ~/.local/state/depwatch\n$ cp contrib/depwatch.service ~/.config/systemd/user/\n$ systemctl --user enable --now depwatch")}
    <p>The report is written to <code>~/.local/state/depwatch/report.md</code>. To see what the service is doing:</p>
    #{code("$ systemctl --user status depwatch\n$ journalctl --user -u depwatch")}
    #{note("Tip", "A user service starts when you log in and stops when you log out. To keep it running without a login, such as on a server, run <code>loginctl enable-linger</code>.")}

    <h2 id="limits"><span class="num">6</span> Limits</h2>
    <ul>
      <li>Only direct dependencies are listed, not the dependencies of dependencies.</li>
      <li>Private registries are not supported.</li>
      <li>Security advisories are not checked: up to date does not mean free of known vulnerabilities.</li>
      <li>depwatch only reports. It never changes a project.</li>
    </ul>

    <h2 id="development"><span class="num">7</span> Development</h2>
    #{code("$ git clone #{@repo}.git\n$ cd depwatch\n$ mix format --check-formatted\n$ mix compile --warnings-as-errors\n$ mix test\n$ mix run site/build.exs   # rebuilds this page in docs/")}
    <p>An ecosystem is a module in <a href="#{@repo}/tree/main/lib/depwatch/ecosystem"><code>lib/depwatch/ecosystem/</code></a> with two functions: <code>manifest/0</code>, the file or files that mark a project, and <code>dependencies/1</code>, which reads them from a folder. To add one, write the module, add it to the list in <code>lib/depwatch.ex</code>, and teach <code>Depwatch.Registry</code> to ask its registry.</p>
    #{note("Warning", "Manifests are untrusted input. Parse them as text or data; never evaluate them, and never turn their contents into atoms.")}

    <h2 id="troubleshooting"><span class="num">8</span> Troubleshooting</h2>
    <h3 id="http-403"><span class="num">8.1</span> check failed: HTTP 403 or HTTP 429</h3>
    <p>For a dependency from GitHub, this is usually the limit on anonymous requests. Set a <a href="#github-token">GitHub token</a>.</p>
    <h3 id="http-404"><span class="num">8.2</span> check failed: HTTP 404</h3>
    <p>The registry does not know the package: it is private, or its name is wrong. For a dependency from GitHub, the repository may be private or have tags but no releases.</p>
    <h3 id="http-301"><span class="num">8.3</span> check failed: HTTP 301</h3>
    <p>The package or repository was renamed. depwatch does not follow redirects: use the new name in the manifest.</p>
    <h3 id="could-not-read"><span class="num">8.4</span> could not read a folder</h3>
    <p>A manifest or lockfile in that folder is not valid. The message goes to standard error, and the rest of the report is not affected.</p>

    <h2 id="see-also"><span class="num">9</span> See also</h2>
    <ul>
      <li><a href="#{@repo}">Source code</a> on GitHub</li>
      <li><a href="https://hexdocs.pm/hex/Mix.Tasks.Hex.Outdated.html">mix hex.outdated</a> and <a href="https://docs.npmjs.com/cli/commands/npm-outdated">npm outdated</a>, the package managers' own checks</li>
      <li><a href="https://docs.github.com/en/code-security/dependabot">Dependabot</a>, which opens pull requests for updates</li>
    </ul>
    </main>
    <footer class="foot">This page is generated by <a href="#{@repo}/blob/main/site/build.exs"><code>site/build.exs</code></a>.</footer>
    </body>
    </html>
    """
  end

  # ------------------------------------------------------------------ build

  def build do
    File.mkdir_p!(@out)
    File.write!(Path.join(@out, "index.html"), page())
    File.write!(Path.join(@out, ".nojekyll"), "")
    IO.puts("Wrote #{@out}/index.html")
  end
end

Depwatch.Site.build()
