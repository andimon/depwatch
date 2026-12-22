defmodule DepwatchTest do
  use ExUnit.Case, async: true

  alias Depwatch.{CLI, Interval, Registry, Report, Version}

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

    report = Report.render([{dir, Depwatch.check(dir, latest)}], :markdown)

    assert report =~ "1 of 2 outdated."
    assert report =~ "| a | 1.0.0 | 2.0.0 | major update | package.json |"
    assert report =~ "check failed: HTTP 404"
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
