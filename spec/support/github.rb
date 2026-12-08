module GithubHelpers
  GITHUB_TOKEN = "ghp_Spec9TokenR8zQm2Lx9vTn4Kp7Wd1Yc6Hb3J".freeze

  def github_credential
    Varydn::Audit::Github::Credential.new(GITHUB_TOKEN)
  end

  def github_url(path, query = {})
    url = "https://api.github.com/#{path.delete_prefix("/")}"
    query.empty? ? url : "#{url}?#{URI.encode_www_form(query.sort.to_h)}"
  end

  def stub_github(path, body: {}, status: 200, headers: {}, query: {})
    stub_request(:get, github_url(path, query)).to_return(
      status:, body: body.is_a?(String) ? body : JSON.generate(body),
      headers: { "Content-Type" => "application/json" }.merge(headers)
    )
  end

  def next_page_link(path, query)
    { "Link" => %(<#{github_url(path, query)}>; rel="next", <#{github_url(path, query)}>; rel="last") }
  end
end

RSpec.configure { |config| config.include GithubHelpers }
