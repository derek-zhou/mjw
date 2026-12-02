import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

if config_env() == :prod do
  mjw_secret_key_base =
    System.get_env("MJW_SECRET_KEY_BASE") ||
      raise """
      environment variable MJW_SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  config :mjw, MjwWeb.Endpoint,
    url: [host: "mjw.3qin.us", scheme: "https", port: 443],
    http: [
      ip: {127, 0, 0, 1},
      port: 4000
    ],
    cache_static_manifest: "priv/static/cache_manifest.json",
    secret_key_base: mjw_secret_key_base
end
