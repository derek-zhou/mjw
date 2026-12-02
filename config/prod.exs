import Config

# Configure your database
config :mjw, Mjw.Repo,
  database: "mjw",
  socket_dir: "/var/run/postgresql",
  show_sensitive_data_on_connection_error: true,
  pool_size: 10

config :mjw, MjwWeb.Endpoint,
  server: true,
  check_origin: true,
  code_reloader: false,
  debug_errors: false

config :mjw,
  default_web_domain: "mjw.3qin.us"

# Do not print debug messages in production
config :logger, level: :info

# Runtime production configuration, including reading
# of environment variables, is done on config/runtime.exs.
