defmodule DepwatchTest do
  use ExUnit.Case, async: true

  alias Depwatch.{CLI, Interval, Language, Registry, Report, Version}

  @moduletag :tmp_dir

  defp write(dir, file, content) do
    path = Path.join(dir, file)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
  end

  defp versions(dir), do: Map.new(Depwatch.scan(dir), &{&1.name, {&1.source, &1.current}})

  test "reads Elixir dependencies without running the project", %{tmp_dir: dir} do
    write(dir, "mix.exs", """
    defmodule Sample.MixProject do
      File.write!("#{dir}/executed", "")
      def project, do: [app: :sample, deps: deps()]

      defp deps do
        [
          {:jason, "~> 1.4"},
          {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
          {:daisyui, github: "saadeghi/daisyui", tag: "v5.5.20", app: false},
          {:local, path: "../local"}
        ]
      end
    end
    """)

    write(dir, "mix.lock", ~s(%{"jason": {:hex, :jason, "1.4.5", "abc", [:mix], [], "hexpm"}}))

    assert versions(dir) == %{
             "jason" => {:hex, "1.4.5"},
             "credo" => {:hex, "1.7"},
             "saadeghi/daisyui" => {:github, "v5.5.20"}
           }

    refute File.exists?(Path.join(dir, "executed"))
  end

  test "reads Node dependencies, in subfolders too", %{tmp_dir: dir} do
    write(dir, "web/package.json", ~s({"dependencies": {"a": "^1.0.0", "b": "file:../b"}}))

    write(
      dir,
      "web/package-lock.json",
      ~s({"packages": {"node_modules/a": {"version": "1.2.0"}}})
    )

    write(dir, "web/node_modules/c/package.json", ~s({"dependencies": {"d": "1.0.0"}}))

    assert versions(dir) == %{"a" => {:npm, "1.2.0"}}
  end

  test "reads Python dependencies", %{tmp_dir: dir} do
    write(dir, "pyproject.toml", """
    [project]
    name = "sample"
    dependencies = [
      "uvicorn[standard]>=0.30",
      "httpx",
    ]
    """)

    write(dir, "uv.lock", ~s([[package]]\nname = "httpx"\nversion = "0.27.0"\n))
    write(dir, "requirements.txt", "# pinned\nDjango==5.0.1\n-r other.txt\n")

    assert versions(dir) == %{
             "uvicorn" => {:pypi, "0.30"},
             "httpx" => {:pypi, "0.27.0"},
             "django" => {:pypi, "5.0.1"}
           }
  end

  test "reads Rust and Go dependencies", %{tmp_dir: dir} do
    write(dir, "Cargo.toml", """
    [package]
    version = "0.1.0"

    [dependencies]
    serde = { version = "1.0", features = ["derive"] }
    anyhow = "^1.0.80"
    mine = { path = "../mine" }

    [dev-dependencies.tempfile]
    version = "3.10"
    """)

    write(dir, "go.mod", """
    module example.com/sample

    go 1.22

    require (
    \tgithub.com/pkg/errors v0.9.1
    \tgolang.org/x/sys v0.1.0 // indirect
    )
    """)

    assert versions(dir) == %{
             "serde" => {:crates, "1.0"},
             "anyhow" => {:crates, "1.0.80"},
             "tempfile" => {:crates, "3.10"},
             "github.com/pkg/errors" => {:go, "v0.9.1"}
           }
  end

  test "compares versions" do
    assert Version.status("1.2.3", "2.0.0") == :major
    assert Version.status("1.2.3", "1.3.0") == :minor
    assert Version.status("v1.2.3", "1.2.4") == :patch
    assert Version.status("1.2", "1.2.0") == :current
    assert Version.status("2.0.0-rc.1", "2.0.0") == :patch
    assert Version.status("2.1.0", "2.0.0") == :current
    assert Version.status(nil, "1.0.0") == :unknown
  end

  test "asks the registry and reports results", %{tmp_dir: dir} do
    write(dir, "package.json", ~s({"dependencies": {"a": "1.0.0", "b": "1.0.0"}}))

    latest = fn
      :npm, "a" -> {:ok, "2.0.0"}
      :npm, "b" -> {:error, "HTTP 404"}
    end

    report = Report.render([{dir, [], Depwatch.check(dir, latest)}], :markdown)

    assert report =~ "1 of 2 dependencies outdated."
    assert report =~ "| a | 1.0.0 | 2.0.0 | major update | package.json |"
    assert report =~ "check failed: HTTP 404"
  end

  # {name, version, basis, file} of every language found.
  defp languages(dir) do
    dir
    |> Depwatch.scan_languages()
    |> Enum.map(&{&1.name, &1.current, &1.basis, &1.manifest})
    |> Enum.sort()
  end

  # endoflife.date's answer for two version lines, the older one out of support.
  defp releases(_name) do
    {:ok,
     [
       %{"name" => "1.20", "latest" => %{"name" => "1.20.5"}, "isEol" => false, "eolFrom" => nil},
       %{
         "name" => "1.15",
         "latest" => %{"name" => "1.15.8"},
         "isEol" => true,
         "eolFrom" => "2026-06-03"
       }
     ]}
  end

  test "reads language versions from the project's files", %{tmp_dir: dir} do
    write(dir, "a/mix.exs", ~s(defmodule A do\n def project, do: [elixir: "~> 1.18"]\nend))
    write(dir, "a/.tool-versions", "# pinned\nerlang 27.3.4\nelixir 1.18.1-otp-27\n")
    write(dir, "b/package.json", ~s({"engines": {"node": ">=18"}}))
    write(dir, "b/.nvmrc", "v20.11.0\n")
    write(dir, "c/pyproject.toml", ~s([project]\nrequires-python = "<4,>=3.10"\n))
    write(dir, "c/.python-version", "3.12\n")
    write(dir, "d/Cargo.toml", ~s([package]\nrust-version = "1.75"\n))
    write(dir, "d/rust-toolchain.toml", ~s([toolchain]\nchannel = "1.80.0"\n))
    write(dir, "e/go.mod", "module example.com/e\n\ngo 1.22\n\ntoolchain go1.22.5\n")

    assert languages(dir) == [
             {"elixir", "1.18.1", :exact, "a/.tool-versions"},
             {"erlang", "27.3.4", :exact, "a/.tool-versions"},
             {"go", "1.22.5", :exact, "e/go.mod"},
             {"nodejs", "20.11.0", :exact, "b/.nvmrc"},
             {"python", "3.12", :exact, "c/.python-version"},
             {"rust", "1.80.0", :exact, "d/rust-toolchain.toml"}
           ]
  end

  test "looks for language versions in the folders above", %{tmp_dir: dir} do
    write(dir, ".tool-versions", "nodejs 20.1.0\n")
    write(dir, "app/assets/package.json", "{}")
    path = Path.join(dir, "app")

    assert languages(path) == [{"nodejs", "20.1.0", :exact, Path.join(dir, ".tool-versions")}]
  end

  # `system` and the like stop the search, so the machine's own files cannot matter here.
  test "knows the minimum without an exact version", %{tmp_dir: dir} do
    write(dir, ".tool-versions", "elixir system\nerlang system\ngolang system\nrust system\n")
    write(dir, "a/mix.exs", ~s(defmodule A do\n def project, do: [elixir: "~> 1.18"]\nend))
    write(dir, "b/package.json", ~s({"engines": {"node": "^18.2 || >=20"}}))
    write(dir, "b/.nvmrc", "lts/*\n")
    write(dir, "c/pyproject.toml", ~s([project]\nrequires-python = "<4,>=3.10"\n))
    write(dir, "c/.python-version", "system\n")
    write(dir, "d/Cargo.toml", ~s([package]\nrust-version = "1.75"\n))
    write(dir, "e/go.mod", "module example.com/e\n\ngo 1.22\n")

    assert languages(dir) == [
             {"elixir", "1.18", :minimum, "a/mix.exs"},
             {"erlang", nil, nil, nil},
             {"go", "1.22", :minimum, "e/go.mod"},
             {"nodejs", "18.2", :minimum, "b/package.json"},
             {"python", "3.10", :minimum, "c/pyproject.toml"},
             {"rust", "1.75", :minimum, "d/Cargo.toml"}
           ]
  end

  test "prefers the installed version to the minimum", %{tmp_dir: dir} do
    write(dir, ".tool-versions", "elixir system\nerlang system\n")
    write(dir, "mix.exs", ~s(defmodule A do\n def project, do: [elixir: "~> 1.15"]\nend))

    installed = fn
      [{"elixir", _}] -> "1.20.1"
      [{"erl", _}] -> nil
    end

    assert [%{name: "elixir", current: "1.20.1", basis: :installed, manifest: nil}] =
             Depwatch.check_languages(dir, &releases/1, installed)

    assert [%{name: "elixir", current: "1.15", basis: :minimum}] =
             Depwatch.check_languages(dir, &releases/1, fn _ -> nil end)
  end

  test "never runs a program when the project names the version", %{tmp_dir: dir} do
    write(dir, "package.json", "{}")
    write(dir, ".nvmrc", "1.20.1")

    assert [%{status: :patch}] =
             Depwatch.check_languages(dir, &releases/1, fn _ -> flunk("ran a program") end)
  end

  test "reports languages and their support", %{tmp_dir: dir} do
    write(dir, "a/package.json", "{}")
    write(dir, "a/.nvmrc", "1.15.7")
    write(dir, "b/package.json", "{}")
    write(dir, "b/.nvmrc", "1.20")
    write(dir, "c/package.json", ~s({"engines": {"node": ">=1.15"}}))
    write(dir, "c/.nvmrc", "node")

    languages = Depwatch.check_languages(dir, &releases/1, fn _ -> nil end)
    report = Report.render([{dir, languages, []}], :markdown)

    assert report =~
             "| nodejs | 1.15.7 | 1.20.5 | minor update, no longer supported since 2026-06-03 | a/.nvmrc |"

    assert report =~ "| nodejs | 1.20 | 1.20.5 | up to date, supported | b/.nvmrc |"

    assert report =~
             "| nodejs | 1.15 | 1.20.5 | minimum version, no longer supported since 2026-06-03 | c/package.json |"

    json = JSON.decode!(Report.render([{dir, languages, []}], :json))
    assert %{"projects" => [%{"languages" => [first | _]}]} = json
    assert %{"supported" => false, "latest_supported" => "1.15.8", "basis" => "exact"} = first
    refute Map.has_key?(first, "commands")
  end

  test "keeps the languages when their releases are not available", %{tmp_dir: dir} do
    write(dir, "package.json", "{}")
    write(dir, ".nvmrc", "20.1.0")
    languages = Depwatch.check_languages(dir, fn _ -> {:error, "HTTP 503"} end)

    assert Report.render([{dir, languages, []}], :markdown) =~
             "| nodejs | 20.1.0 | ? | check failed: HTTP 503 | .nvmrc |"
  end

  test "asks an installed program for its version" do
    assert Language.installed([
             {"not-a-program", []},
             {"elixir", ["-e", "IO.puts(System.version())"]}
           ]) =~ ~r/^1\.\d+\.\d+/

    assert Language.installed([{"not-a-program", []}]) == nil
  end

  test "a full version is compared in full, however short it is", %{tmp_dir: dir} do
    write(dir, "mix.exs", "defmodule A do\nend")
    write(dir, ".tool-versions", "elixir system\nerlang 29.2\n")

    releases = fn _ ->
      {:ok, [%{"name" => "29", "latest" => %{"name" => "29.2.1"}, "isEol" => false}]}
    end

    assert [%{name: "erlang", status: :patch}] =
             Depwatch.check_languages(dir, releases, fn _ -> nil end)
  end

  test "asks endoflife.date for releases" do
    get = fn "https://endoflife.date/api/v1/products/go/" ->
      {:ok, %{"result" => %{"releases" => [%{"name" => "1.27"}]}}}
    end

    assert Registry.releases("go", get) == {:ok, [%{"name" => "1.27"}]}
    assert {:error, _} = Registry.releases("go", fn _ -> {:ok, %{}} end)
  end

  test "escapes capitals for the Go proxy" do
    get = fn url ->
      assert url == "https://proxy.golang.org/github.com/!burnt!sushi/toml/@latest"
      {:ok, %{"Version" => "v1.4.0"}}
    end

    assert Registry.latest(:go, "github.com/BurntSushi/toml", get) == {:ok, "v1.4.0"}
  end

  test "checks every day by default", %{tmp_dir: dir} do
    assert {:ok, :watch, %{interval: 86_400_000}} = CLI.parse(["watch", dir])
    assert Interval.parse("12h") == {:ok, 43_200_000}
    assert Interval.parse("0d") == :error
    assert Interval.parse("31d") == :error
    assert {:error, _} = CLI.parse(["watch", "-i", "soon", dir])
  end
end
