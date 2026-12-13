import Config

if File.exists?(Path.expand("../maintainer/config.exs", __DIR__)) do
  import_config "../maintainer/config.exs"
end

# Import environment-specific config
if File.exists?("config/#{Mix.env()}.exs") do
  import_config "#{Mix.env()}.exs"
end
