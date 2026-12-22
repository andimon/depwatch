defmodule Depwatch.Registry do
  @moduledoc "Asks each public registry for the latest stable version."

  @doc "Returns `{:ok, version}` or `{:error, reason}`. `get` fetches a URL as decoded JSON."
  def latest(source, name, get \\ &get/1)

  def latest(:hex, name, get) do
    with {:ok, body} <- get.("https://hex.pm/api/packages/#{encode(name)}"),
         do: found(body["latest_stable_version"] || body["latest_version"])
  end

  def latest(:npm, name, get) do
    with {:ok, body} <- get.("https://registry.npmjs.org/#{name}/latest"),
         do: found(body["version"])
  end

  def latest(:pypi, name, get) do
    with {:ok, body} <- get.("https://pypi.org/pypi/#{encode(name)}/json"),
         do: found(body["info"]["version"])
  end

  def latest(:crates, name, get) do
    with {:ok, body} <- get.("https://crates.io/api/v1/crates/#{encode(name)}"),
         do: found(body["crate"]["max_stable_version"])
  end

  def latest(:go, name, get) do
    # The Go proxy writes capital letters as "!" and the lower case letter.
    module = Regex.replace(~r/[A-Z]/, name, &("!" <> String.downcase(&1)))

    with {:ok, body} <- get.("https://proxy.golang.org/#{module}/@latest"),
         do: found(body["Version"])
  end

  def latest(:github, repo, get) do
    case get.("https://api.github.com/repos/#{repo}/releases/latest") do
      {:ok, body} -> found(body["tag_name"])
      error -> error
    end
  end

  def latest(:git, _name, _get), do: {:error, "only GitHub git dependencies are supported"}

  @doc """
  The releases of a language from endoflife.date, newest first:
  `{:ok, [%{"name" => "1.18", "latest" => %{"name" => "1.18.6"}, ...}]}`.
  """
  def releases(name, get \\ &get/1) do
    case get.("https://endoflife.date/api/v1/products/#{encode(name)}/") do
      {:ok, %{"result" => %{"releases" => [_ | _] = releases}}} -> {:ok, releases}
      {:ok, _} -> {:error, "no releases"}
      error -> error
    end
  end

  defp found(nil), do: {:error, "no stable version"}
  defp found(version), do: {:ok, version}

  defp encode(name), do: URI.encode(name, &URI.char_unreserved?/1)

  def get(url) do
    headers = [{~c"user-agent", ~c"depwatch"}, {~c"accept", ~c"application/json"}]

    ssl = [
      verify: :verify_peer,
      cacerts: :public_key.cacerts_get(),
      customize_hostname_check: [match_fun: :public_key.pkix_verify_hostname_match_fun(:https)]
    ]

    request = {String.to_charlist(url), headers ++ authorization(url)}
    options = [ssl: ssl, timeout: 15_000, autoredirect: false]

    case :httpc.request(:get, request, options, body_format: :binary) do
      {:ok, {{_, 200, _}, _, body}} -> JSON.decode(body)
      {:ok, {{_, status, _}, _, _}} -> {:error, "HTTP #{status}"}
      {:error, reason} -> {:error, inspect(reason)}
    end
  end

  # An optional token raises GitHub's rate limit. It is only ever sent to GitHub's API.
  defp authorization("https://api.github.com/" <> _) do
    case System.get_env("GITHUB_TOKEN") do
      token when token in [nil, ""] -> []
      token -> [{~c"authorization", String.to_charlist("Bearer " <> token)}]
    end
  end

  defp authorization(_), do: []
end
