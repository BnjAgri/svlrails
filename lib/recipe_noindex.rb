class RecipeNoindex
  def initialize(app, host)
    @app = app
    @host = host
  end

  def call(env)
    status, headers, body = @app.call(env)
    if env.fetch("HTTP_HOST", "").split(":", 2).first.to_s.casecmp?(@host)
      headers = headers.merge("x-robots-tag" => "noindex, nofollow")
    end
    [ status, headers, body ]
  end
end
