require "katello_test_helper"

#rubocop:disable Metrics/ModuleLength
module Katello
  #rubocop:disable Metrics/BlockLength
  describe Api::Registry::RegistryProxiesController do
    include Support::ForemanTasks::Task

    def mock_token_query(active_token, revoked_token)
      active_token_query = mock('active_token_query')
      active_token_query.stubs(:first).returns(active_token)
      revoked_token_query = mock('revoked_token_query')
      revoked_token_query.stubs(:first).returns(revoked_token)

      PersonalAccessToken.expects(:where)
                         .with(user_id: User.current.id, name: 'registry', revoked: false)
                         .returns(active_token_query)
      PersonalAccessToken.expects(:where)
                         .with(user_id: User.current.id, name: 'registry', revoked: true)
                         .returns(revoked_token_query)
    end

    def setup_models
      @docker_repo = katello_repositories(:busybox)
      @organization = @docker_repo.product.organization
      @docker_env_repo = katello_repositories(:busybox_view1)
      @rpm_repo = katello_repositories(:fedora_17_x86_64)
      @tag = katello_docker_tags(:one)
      @digest = 'sha256:somedigest'
      @length = '0'
    end

    def setup_permissions
      @read_permission = :view_products
      @create_permission = :create_products
      @update_permission = :edit_products
      @destroy_permission = :destroy_products
      @sync_permission = :sync_products
    end

    before do
      setup_models
      setup_permissions
      setup_controller_defaults_api

      File.delete("#{Rails.root}/tmp/manifest.json") if File.exist?("#{Rails.root}/tmp/manifest.json")
    end

    describe "docker login" do
      it "ping - with cert" do
        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :ping
        assert_response 401
        assert_equal 'registry/2.0', response.headers['Docker-Distribution-API-Version']
        assert_equal "Bearer realm=\"http://test.host/v2/token\"," \
                     "service=\"test.host\"," \
                     "scope=\"repository:registry:pull,push\"",
                     response.headers['Www-Authenticate']
      end

      it "ping - unauthorized" do
        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :ping
        assert_response 401
        assert_equal 'registry/2.0', response.headers['Docker-Distribution-API-Version']
        assert_equal "Bearer realm=\"http://test.host/v2/token\"," \
                     "service=\"test.host\"," \
                     "scope=\"repository:registry:pull,push\"",
                     response.headers['Www-Authenticate']
      end

      it "ping - basic unauthorized" do
        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :ping
        assert_response 401
        assert_equal 'registry/2.0', response.headers['Docker-Distribution-API-Version']
        assert_equal "Bearer realm=\"http://test.host/v2/token\"," \
                     "service=\"test.host\"," \
                     "scope=\"repository:registry:pull,push\"",
                     response.headers['Www-Authenticate']
      end

      it "ping - bearer bad token" do
        User.current = nil
        session[:user] = nil
        @request.env['HTTP_AUTHORIZATION'] = "Bearer 12345"

        get :ping
        assert_response 401
        assert_equal 'registry/2.0', response.headers['Docker-Distribution-API-Version']
        assert_equal "Bearer realm=\"http://test.host/v2/token\"," \
                     "service=\"test.host\"," \
                     "scope=\"repository:registry:pull,push\"",
                     response.headers['Www-Authenticate']
      end

      it "ping - bearer expired and/or revoked" do
        User.current = nil
        session[:user] = nil
        @request.env['HTTP_AUTHORIZATION'] = "Bearer 12345"

        token = mock('token')
        token.stubs('active?').returns(false)
        PersonalAccessToken.expects(:find_by_token).with("12345").returns(token)

        get :ping
        assert_response 401
        assert_equal 'registry/2.0', response.headers['Docker-Distribution-API-Version']
        assert_equal "Bearer realm=\"http://test.host/v2/token\"," \
                     "service=\"test.host\"," \
                     "scope=\"repository:registry:pull,push\"",
                     response.headers['Www-Authenticate']
      end

      it "ping - bearer authorized" do
        user = User.current
        User.current = nil
        session[:user] = nil
        @request.env['HTTP_AUTHORIZATION'] = "Bearer 12345"

        token = mock('token')
        token.stubs('active?').returns(true)
        token.stubs(:user_id).returns(user.id)
        PersonalAccessToken.expects(:find_by_token).with("12345").returns(token)

        get :ping
        assert_response 200
        assert_equal 'registry/2.0', response.headers['Docker-Distribution-API-Version']
        assert_nil response.headers['Www-Authenticate']
      end

      it "ping - basic authorized" do
        get :ping
        assert_response 200
        assert_equal 'registry/2.0', response.headers['Docker-Distribution-API-Version']
        assert_nil response.headers['Www-Authenticate']
      end

      it "token - no 'registry' token yet" do
        mock_token_query(nil, nil)

        issue_time = Time.now
        expiry_time = 30.minutes.from_now
        tolerance = 3.seconds

        token = mock('token')
        token.stubs(:token).returns("12345")
        token.stubs(:generate_token).returns("12345")
        token.stubs(:user_id).returns(User.current.id)
        token.stubs(:expires_at).returns("#{expiry_time.rfc3339}")
        token.stubs(:created_at).returns("#{issue_time.rfc3339}")
        token.stubs('save!').returns(true)
        PersonalAccessToken.expects(:new).returns(token)

        get :token, params: { account: User.name }
        assert_response 200
        assert_equal 'registry/2.0', response.headers['Docker-Distribution-API-Version']
        body = JSON.parse(response.body)
        assert_equal "12345", body['token']

        response_issue_time = body['issued_at'].to_time
        response_expiry_time = response_issue_time + body['expires_in'].seconds
        assert (response_expiry_time - tolerance) < expiry_time
        assert (response_expiry_time + tolerance) > expiry_time
      end

      it "token - has 'registry' token" do
        issue_time = Time.now
        expiry_time = 30.minutes.from_now
        tolerance = 3.seconds

        token = mock('token')
        token.stubs(:token).returns("12345")
        token.stubs(:generate_token).returns("12345")
        token.stubs(:user_id).returns(User.current.id)
        token.stubs(:expires_at).returns(expiry_time.rfc3339)
        token.stubs(:created_at).returns(issue_time.rfc3339)
        token.stubs('save!').returns(true)
        token.expects('expires_at=').returns(true)

        active_token_query = mock('active_token_query')
        active_token_query.stubs(:first).returns(token)

        PersonalAccessToken.expects(:where)
                           .with(user_id: User.current.id, name: 'registry', revoked: false)
                           .returns(active_token_query)
        PersonalAccessToken.expects(:new).never

        get :token, params: { account: User.name }
        assert_response 200
        assert_equal 'registry/2.0', response.headers['Docker-Distribution-API-Version']
        body = JSON.parse(response.body)
        assert_equal "12345", body['token']

        response_issue_time = body['issued_at'].to_time
        response_expiry_time = response_issue_time + body['expires_in'].seconds
        assert (response_expiry_time - tolerance) < expiry_time
        assert (response_expiry_time + tolerance) > expiry_time
      end

      it "token - unscoped is authorized" do
        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :token
        assert_response 200
      end

      it "token - allow unauthenticated pull" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!
        @docker_repo.environment.registry_unauthenticated_pull = true
        @docker_repo.environment.save!

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :token, params: { scope: "repository:#{@docker_repo.container_repository_name}:pull" }
        assert_response 200
      end

      it "token - do not allow unauthenticated pull" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!
        @docker_repo.environment.registry_unauthenticated_pull = false
        @docker_repo.environment.save!

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :token, params: { scope: "repository:#{@docker_repo.container_repository_name}:pull" }
        assert_response 401
      end

      it "token - allow cert-based pull" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!
        @docker_repo.environment.registry_unauthenticated_pull = false
        @docker_repo.environment.save!

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        request.headers.merge!(HTTP_SSL_CLIENT_VERIFY: 'SUCCESS', HTTP_SSL_CLIENT_S_DN: "O=#{@docker_repo.organization.label}")
        get :token, params: { scope: "repository:#{@docker_repo.container_repository_name}:pull" }
        assert_response 200
      end

      it "token - smart-proxy certificate authentication is not used for the token action" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!
        @docker_repo.environment.registry_unauthenticated_pull = false
        @docker_repo.environment.save!

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        # registry_authorize (and therefore auth_smart_proxy/smart-proxy certificate
        # detection) is excluded from the :token action's before_action chain, so a
        # smart proxy must never be detected here; only the pre-existing
        # ssl_client_authorized?/bearer-token flow applies.
        @controller.expects(:auth_smart_proxy).never
        get :token, params: { scope: "repository:#{@docker_repo.container_repository_name}:pull" }
        assert_response 401
      end

      it "token - do not allow unauthenticated push" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!
        @docker_repo.environment.registry_unauthenticated_pull = true
        @docker_repo.environment.save!

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :token, params: { scope: "repository:#{@docker_repo.container_repository_name}:push" }
        assert_response 401
      end

      it "token - new login with revoked token deletes revoked token and creates new token" do
        revoked_token = mock('revoked_token')
        revoked_token.expects(:destroy!)

        mock_token_query(nil, revoked_token)

        issue_time = Time.now
        expiry_time = 30.minutes.from_now

        new_token = mock('new_token')
        new_token.stubs(:token).returns("new_token_value")
        new_token.stubs(:generate_token).returns("new_token_value")
        new_token.stubs(:expires_at).returns(expiry_time.rfc3339)
        new_token.stubs(:created_at).returns(issue_time.rfc3339)
        new_token.stubs('save!').returns(true)
        PersonalAccessToken.expects(:new).returns(new_token)

        @request.env['HTTP_AUTHORIZATION'] = 'Basic ' + Base64.strict_encode64("#{User.current.login}:secret")

        get :token, params: { account: User.current.login }
        assert_response 200
        body = JSON.parse(response.body)
        assert_equal "new_token_value", body['token']
      end

      it "token - revoked token with Bearer auth returns unauthorized" do
        # having bearer authentication (as opposed to basic uname + password) implies a non-login operation
        mock_token_query(nil, mock('revoked_token'))

        @request.env['HTTP_AUTHORIZATION'] = 'Bearer some_revoked_token'

        get :token, params: { account: User.current.login }
        assert_response 401
      end

      it "token - revoked token with scope returns unauthorized" do
        # having a scope implies a non-login operation
        @docker_repo.set_container_repository_name
        @docker_repo.save!

        mock_token_query(nil, mock('revoked_token'))

        @request.env['HTTP_AUTHORIZATION'] = 'Basic ' + Base64.strict_encode64("#{User.current.login}:secret")

        get :token, params: { account: User.current.login, scope: "repository:#{@docker_repo.container_repository_name}:pull" }
        assert_response 401
      end

      # A failed Basic-auth on a registry_authorize action used to render a 401
      # (via Foreman's `authorize`) and then call `unauthorized`, rendering a second
      # time and raising DoubleRenderError -> opaque 500. registry_authorize must not
      # render again when a response has already been produced.
      it "registry_authorize does not double-render on failed basic auth" do
        @controller.stubs(:find_readable_repository).returns(nil)
        @controller.stubs(:require_user_authorization?).returns(true)
        # simulate authenticate_from_request having already rendered (e.g. Foreman authorize 401)
        @controller.stubs(:authenticate_from_request).returns(false)
        @controller.stubs(:performed?).returns(true)
        # unauthorized must NOT be called again once a response is already performed
        @controller.expects(:unauthorized).never
        refute @controller.send(:registry_authorize)
      end

      it "registry_authorize renders unauthorized when nothing rendered yet" do
        @controller.stubs(:find_readable_repository).returns(nil)
        @controller.stubs(:require_user_authorization?).returns(true)
        @controller.stubs(:authenticate_from_request).returns(false)
        @controller.stubs(:performed?).returns(false)
        @controller.expects(:unauthorized).once.returns(false)
        refute @controller.send(:registry_authorize)
      end
    end

    describe "catalog" do
      it "displays all images for authenticated requests" do
        @docker_repo.set_container_repository_name
        @docker_env_repo.set_container_repository_name
        org = @docker_repo.organization

        repo = katello_repositories(:busybox_dev)
        repo.set_container_repository_name
        assert repo.save!
        repo.environment.registry_unauthenticated_pull = false
        assert repo.environment.save!

        get :catalog
        assert_response 200
        body = JSON.parse(response.body)
        assert_equal(body['repositories'].compact.sort,
                     ["busybox",
                      "empty_organization/dev_label/published_dev_view/puppet_product/busybox",
                      "#{org.label.downcase}-puppet_product-busybox",
                      "id/1/2/container-push-repo"].sort)
      end

      it "shows only available images for unauthenticated requests" do
        @docker_repo.set_container_repository_name
        @docker_env_repo.set_container_repository_name
        @docker_repo.environment.registry_unauthenticated_pull = true
        assert @docker_repo.environment.save!

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :catalog
        assert_response 200
        body = JSON.parse(response.body)
        assert_equal(["busybox", "empty_organization-puppet_product-busybox", "id/1/2/container-push-repo"], body['repositories'].compact.sort)
      end

      it "cert auth does not show unauthenticated repos from other LCEs" do
        # Set up library repo that host will have access to
        @docker_repo.set_container_repository_name
        assert @docker_repo.save!
        @docker_repo.environment.registry_unauthenticated_pull = false
        assert @docker_repo.environment.save!

        # Set up a dev environment repo with unauthenticated pull enabled
        dev_repo = katello_repositories(:busybox_dev)
        dev_repo.set_container_repository_name
        assert dev_repo.save!
        dev_repo.environment.registry_unauthenticated_pull = true
        assert dev_repo.environment.save!

        # Create a host registered to Library environment with acme_default CV
        # busybox (@docker_repo) is in library environment with acme_default CV
        host = FactoryBot.create(:host, :with_content, :with_subscription,
                                 :content_view => katello_content_views(:acme_default),
                                 :lifecycle_environment => katello_environments(:library),
                                 :organization => @organization)

        # Mock certificate authentication for the host
        uuid = host.subscription_facet.uuid
        client_cert = mock('client_cert')
        client_cert.stubs(:uuid).returns(uuid)
        ::Cert::RhsmClient.expects(:new).returns(client_cert)
        @controller.expects(:cert_present?).returns(true)
        @controller.expects(:cert_from_request).returns('cert_data')
        @controller.expects(:authenticate_client).returns(true)

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :catalog
        assert_response 200
        body = JSON.parse(response.body)

        repos = body['repositories'].compact

        # Host should see @docker_repo from its registered Library LCE
        assert_includes repos, @docker_repo.container_repository_name,
          "Host should see repos from its registered LCE (Library)"

        # Host should NOT see dev repos even though dev has unauthenticated pull enabled
        # because dev environment is not in the host's registered LCEs
        refute_includes repos, dev_repo.container_repository_name,
          "Host should not see unauthenticated repos from non-registered LCEs (dev)"
      end
    end

    describe "docker search" do
      it "search" do
        @docker_repo.set_container_repository_name
        @docker_env_repo.set_container_repository_name
        org = @docker_repo.organization
        per_page = 25
        scoped_results = {
          total: 100,
          subtotal: 2,
          page: 1,
          per_page: per_page,
          results: [@docker_repo, @docker_env_repo],
        }
        @controller.stubs(:scoped_search).returns(scoped_results)
        get :v1_search, params: { q: "abc", n: 2 }
        assert_response 200
        body = JSON.parse(response.body)
        assert_equal(body,
                      "num_results" => 2,
                      "query" => "abc",
                      "results" => [{ "name" => "#{org.label.downcase}/puppet_product/busybox", "description" => nil },
                                    { "name" => "#{org.label.downcase}/published_library_view/1_0/puppet_product/busybox", "description" => nil }]
                    )
      end

      it "blocks search for podman" do
        @docker_repo.set_container_repository_name
        @docker_env_repo.set_container_repository_name
        @request.env['HTTP_DOCKER_DISTRIBUTION_API_VERSION'] = "registry/2.0"
        get :v1_search, params: { q: "abc", n: 2 }
        assert_response 404
      end

      it "show unauthenticated repositories" do
        repo = katello_repositories(:busybox_dev)
        repo.set_container_repository_name
        assert repo.save!
        repo.environment.registry_unauthenticated_pull = true
        assert repo.environment.save!

        @controller.stubs(:authenticate).returns(false)
        User.current = nil
        get :v1_search, params: { n: 2 }
        assert true
        assert_response 200
        body = JSON.parse(response.body)
        assert_equal 1, body["results"].length
        assert_equal "#{repo.organization.label.downcase}/dev_label/published_dev_view/puppet_product/busybox", body["results"][0]["name"]
      end

      it "show unauthenticated repositories for head requests" do
        repo = katello_repositories(:busybox_dev)
        repo.set_container_repository_name
        assert repo.save!
        repo.environment.registry_unauthenticated_pull = true
        assert repo.environment.save!

        @controller.stubs(:authenticate).returns(false)
        User.current = nil
        head :v1_search, params: { n: 2 }
        assert true
        assert_response 200
      end

      it "does not show archived versions" do
        User.current = User.find(users('admin').id)
        repo = katello_repositories(:busybox)
        repo.set_container_repository_name
        repo.environment_id = nil
        assert repo.save!
        assert repo.archive?

        non_archive_repo = katello_repositories(:busybox_dev)
        non_archive_repo.set_container_repository_name
        non_archive_repo.save!
        refute non_archive_repo.archive?

        get :v1_search
        assert_response 200
        body = JSON.parse(response.body)

        refute_includes body["results"],
          { "name" => repo.container_repository_name, "description" => nil }
        assert_includes body["results"],
          { "name" => non_archive_repo.container_repository_name, "description" => nil }
      end

      it "shows N repositories" do
        User.current = User.find(users('admin').id)

        get :v1_search, params: { n: 2 }
        assert_response 200
        body = JSON.parse(response.body)
        assert_equal 2, body["results"].length
      end
    end

    describe "check blob" do
      it "proxies headers from pulp" do
        mock_pulp_response = mock
        mock_pulp_response.stubs(:code).returns(200)
        mock_pulp_response.stubs(:headers).returns({
                                                     content_type: 'application/octet-stream',
                                                     content_length: '127225440',
                                                   })

        Resources::Registry::Proxy.expects(:get).with(anything, 'Accept' => 'application/json').returns(mock_pulp_response)

        @request.headers['Accept'] = 'application/json'
        head :check_blob, params: { repository: @docker_repo.name, digest: @digest }

        assert_response 200
        assert_equal 'application/octet-stream', response.headers['Content-Type']
        assert_equal '127225440', response.headers['Content-Length']
      end

      it "forwards */* instead of a blank Accept header, which Pulp rejects with 406" do
        mock_pulp_response = mock
        mock_pulp_response.stubs(:code).returns(200)
        mock_pulp_response.stubs(:headers).returns({})

        Resources::Registry::Proxy.expects(:get).with(anything, 'Accept' => '*/*').returns(mock_pulp_response)

        @request.headers['Accept'] = ''
        head :check_blob, params: { repository: @docker_repo.name, digest: @digest }

        assert_response 200
      end

      it "forwards */* when the Accept header is missing" do
        mock_pulp_response = mock
        mock_pulp_response.stubs(:code).returns(200)
        mock_pulp_response.stubs(:headers).returns({})

        Resources::Registry::Proxy.expects(:get).with(anything, 'Accept' => '*/*').returns(mock_pulp_response)

        @request.env.delete('HTTP_ACCEPT')
        head :check_blob, params: { repository: @docker_repo.name, digest: @digest }

        assert_response 200
      end
    end

    describe "docker pull" do
      it "pull manifest - protected" do
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)
        Resources::Registry::Proxy.stubs(:get).returns(stubbed: true)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        allowed_perms = [:create_personal_access_tokens]
        denied_perms = []
        assert_protected_action(:pull_manifest, allowed_perms, denied_perms, [@organization]) do
          get :pull_manifest, params: { repository: @docker_repo.name, tag: @tag.name }
        end
      end

      it "pull manifest - success" do
        manifest = '{"mediaType":"MEDIATYPE"}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)
        Resources::Registry::Proxy.stubs(:get).returns(manifest)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        get :pull_manifest, params: { repository: @docker_repo.name, tag: @tag.name }
        assert_response 200
        assert_equal(manifest, response.body)
        assert_equal response.header['Content-Length'], '0'
        assert response.header['Content-Type'] =~ /MEDIATYPE/
        assert_equal @digest, response.header['Docker-Content-Digest']
      end

      it "pull manifest - excludes SSL client headers while forwarding other headers" do
        manifest = '{"mediaType":"MEDIATYPE"}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)

        request.env['HTTPS'] = 'on'
        request.env['HTTP_FOO'] = 'bar'

        # simulate 10,345 byte cert header
        request.env['HTTP_SSL_CLIENT_CERT'] = 'x' * 10_345
        request.env['HTTP_SSL_CLIENT_VERIFY'] = 'SUCCESS'
        request.env['HTTP_SSL_CLIENT_S_DN'] = 'CN=client'
        request.env['HTTP_X_RHSM_SSL_CLIENT_CERT'] = "k.crt"
        request.headers['Accept'] = 'application/vnd.oci.image.manifest.v1+json'

        expected_headers = {"HOST" => "test.host", "USER-AGENT" => "Rails Testing",
                            "AUTHORIZATION" => request.env['HTTP_AUTHORIZATION'],
                            "ACCEPT" => "application/vnd.oci.image.manifest.v1+json",
                            "ACCEPT-LANGUAGE" => "en-US", "FOO" => "bar", "COOKIE" => ""}
        Resources::Registry::Proxy.expects(:get).
          with('/v2/busybox/manifests/one', expected_headers).returns(manifest)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        get :pull_manifest, params: { repository: @docker_repo.name, tag: @tag.name }
        assert_response 200
        assert_equal(manifest, response.body)
        assert_equal response.header['Content-Length'], '0'
        assert response.header['Content-Type'] =~ /MEDIATYPE/
        assert_equal @digest, response.header['Docker-Content-Digest']
      end

      it "pull manifest - missing Accept header" do
        manifest = '{"mediaType":"MEDIATYPE"}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        request.env.delete('HTTP_ACCEPT')
        request.env['HTTP_X_RHSM_SSL_CLIENT_CERT'] = "k.crt"
        request.env['HTTP_SSL_CLIENT_CERT'] = ''
        expected_headers = {"HOST" => "test.host", "USER-AGENT" => "Rails Testing",
                            "AUTHORIZATION" => request.env['HTTP_AUTHORIZATION'],
                            "ACCEPT-LANGUAGE" => "en-US", "COOKIE" => ""}
        Resources::Registry::Proxy.expects(:get).
          with('/v2/busybox/manifests/one', expected_headers).returns(manifest)

        get :pull_manifest, params: { repository: @docker_repo.name, tag: @tag.name }

        assert_response 200
        assert_equal manifest, response.body
      end

      it "pull manifest - empty Accept header" do
        manifest = '{"mediaType":"MEDIATYPE"}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        request.env.delete('HTTP_ACCEPT')
        request.headers['Accept'] = ''
        request.env['HTTP_X_RHSM_SSL_CLIENT_CERT'] = "k.crt"
        request.env['HTTP_SSL_CLIENT_CERT'] = ''
        expected_headers = {"HOST" => "test.host", "USER-AGENT" => "Rails Testing",
                            "AUTHORIZATION" => request.env['HTTP_AUTHORIZATION'],
                            "ACCEPT-LANGUAGE" => "en-US", "COOKIE" => ""}
        expected_headers['ACCEPT'] = ''
        Resources::Registry::Proxy.expects(:get).
          with('/v2/busybox/manifests/one', expected_headers).returns(manifest)

        get :pull_manifest, params: { repository: @docker_repo.name, tag: @tag.name }

        assert_response 200
        assert_equal manifest, response.body
      end

      it "pull manifest - HTTP Header - v1+json" do
        manifest = '{}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)
        Resources::Registry::Proxy.stubs(:get).returns(manifest)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        get :pull_manifest, params: { repository: @docker_repo.name, tag: @tag.name }
        assert_response 200
        assert_equal(manifest, response.body)
        assert_includes response.header['Content-Type'], 'MEDIATYPE'
        assert_equal response.header['Content-Length'], '0'
        assert_equal @digest, response.header['Docker-Content-Digest']
      end

      it "pull manifest - HTTP Header - with signatures" do
        manifest = '{"signatures": [{"signature":"...."}]}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)
        Resources::Registry::Proxy.stubs(:get).returns(manifest)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        get :pull_manifest, params: { repository: @docker_repo.name, tag: @tag.name }
        assert_response 200
        assert_equal(manifest, response.body)
        assert_equal response.header['Content-Length'], @length
        assert_includes response.header['Content-Type'], 'MEDIATYPE'
        assert_equal @digest, response.header['Docker-Content-Digest']
      end

      it "pull manifest no login - success" do
        manifest = '{"mediaType":"MEDIATYPE"}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})

        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)
        Resources::Registry::Proxy.stubs(:get).returns(manifest)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        get :pull_manifest, params: { repository: @docker_repo.name, tag: @tag.name }
        assert_response 200
        assert_equal(manifest, response.body)
        assert_equal response.header['Content-Length'], '0'
        assert response.header['Content-Type'] =~ /MEDIATYPE/
        assert_equal @digest, response.header['Docker-Content-Digest']
      end

      it "pull manifest repo not found" do
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(nil)

        get :pull_manifest, params: { repository: "doesnotexist", tag: "latest" }
        assert_response 404
        response_body = JSON.parse(response.body)
        assert response_body['errors'].length >= 1
        response_body['errors'].first.assert_valid_keys('code', 'message', 'details')
        assert_equal 'NAME_UNKNOWN', response_body['errors'].first['code']
      end

      it "pull manifest repo tag not found" do
        manifest = '{"mediaType":"MEDIATYPE"}'
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)
        Resources::Registry::Proxy.stubs(:get).returns(manifest)

        get :pull_manifest, params: { repository: @docker_repo.name, tag: "doesnotexist" }
        assert_response 404
        response_body = JSON.parse(response.body)
        assert response_body['errors'].length >= 1
        response_body['errors'].first.assert_valid_keys('code', 'message', 'details')
        assert_equal 'MANIFEST_UNKNOWN', response_body['errors'].first['code']
      end

      it "pull manifest repo digest not found" do
        @controller.stubs(:registry_authorize).returns(true)
        @controller.stubs(:find_readable_repository).returns(@docker_repo)

        get :pull_manifest, params: { repository: @docker_repo.name, tag: "sha256:abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789" }
        assert_response 404
        response_body = JSON.parse(response.body)
        assert response_body['errors'].length >= 1
        response_body['errors'].first.assert_valid_keys('code', 'message', 'details')
        assert_equal 'MANIFEST_UNKNOWN', response_body['errors'].first['code']
      end
    end

    describe 'container push' do
      it 'starts a blob upload to Pulp' do
        repo_name = 'test_org/test_product/test_name'
        @controller.expects(:check_blob_push_org_label).returns(true)
        @controller.expects(:check_blob_push_product_label).returns(true)
        @controller.expects(:check_blob_push_container).returns(true)
        @controller.expects(:create_container_repo_if_needed)
        @controller.expects(:save_push_repo_hrefs).returns(true)
        mock_root_repo = mock('root_repo')
        mock_instance_repo = mock('instance_repo')
        mock_root_repo.stubs(:library_instance).returns(mock_instance_repo)
        @controller.stubs(:root_repository).returns(mock_root_repo)

        # The content type should be octet-stream, but action controller
        # throws a non-existence error since Mime::Type.lookup('application/octet-stream').to_sym is nil.
        Resources::Registry::Proxy.expects(:post).with(
              "/v2/#{repo_name}/blobs/uploads",
              is_a(StringIO),
              has_entries('MOCK-TEST' => 123,
                          'Content-Type' => 'application/json',
                          'Content-Length' => '2')
            ).returns(mock_pulp_response(202, { 'Location' => 'Mars' }))
        request.env['HTTP_MOCK_TEST'] = 123
        request.headers['Content-Type'] = 'application/json'
        resp = post :start_upload_blob, params: { repository: repo_name }
        assert_equal resp.code, '202'
        assert_equal 'Mars', resp.headers['Location']
      end

      it 'uploads a blob chunk' do
        repo_name = 'test_org/test_product/test_name'
        uuid = 'uuid'
        @controller.expects(:check_blob_push_org_label).returns(true)
        @controller.expects(:check_blob_push_product_label).returns(true)
        @controller.expects(:check_blob_push_container).returns(true)
        @controller.expects(:create_container_repo_if_needed)
        @controller.expects(:save_push_repo_hrefs).returns(true)
        mock_root_repo = mock('root_repo')
        mock_instance_repo = mock('instance_repo')
        mock_root_repo.stubs(:library_instance).returns(mock_instance_repo)
        @controller.stubs(:root_repository).returns(mock_root_repo)

        # The content type should be octet-stream, but action controller
        # throws a non-existence error since Mime::Type.lookup('application/octet-stream').to_sym is nil.
        Resources::Registry::Proxy.expects(:patch).with(
              "/v2/#{repo_name}/blobs/uploads/#{uuid}",
              '{}',
              has_entries('MOCK-TEST' => 123,
                          'Content-Type' => 'application/json',
                          'Content-Range' => 'bytes 500-1000/65989',
                          'Content-Length' => '2')
            ).returns(mock_pulp_response(202, { 'Location' => 'Mars' }))
        request.env['HTTP_MOCK_TEST'] = 123
        request.headers['Content-Type'] = 'application/json'
        request.headers['Content-Range'] = 'bytes 500-1000/65989'
        request.env['HTTP_MOCK_TEST'] = 123
        resp = patch :upload_blob, params: { repository: repo_name, uuid: uuid }
        assert_equal resp.code, '202'
        assert_equal 'Mars', resp.headers['Location']
      end

      it 'finishes a blob upload to Pulp' do
        repo_name = 'test_org/test_product/test_name'
        uuid = 'uuid'
        @controller.expects(:check_blob_push_org_label).returns(true)
        @controller.expects(:check_blob_push_product_label).returns(true)
        @controller.expects(:check_blob_push_container).returns(true)
        @controller.expects(:create_container_repo_if_needed)
        @controller.expects(:save_push_repo_hrefs).returns(true)
        mock_root_repo = mock('root_repo')
        mock_instance_repo = mock('instance_repo')
        mock_root_repo.stubs(:library_instance).returns(mock_instance_repo)
        @controller.stubs(:root_repository).returns(mock_root_repo)

        # The content type should be octet-stream, but action controller
        # throws a non-existence error since Mime::Type.lookup('application/octet-stream').to_sym is nil.
        Resources::Registry::Proxy.expects(:put).with(
              "/v2/#{repo_name}/blobs/uploads/#{uuid}",
              is_a(StringIO),
              has_entries('MOCK-TEST' => 123,
                          'Content-Type' => 'application/json',
                          'Content-Range' => 'bytes 500-1000/65989',
                          'Content-Length' => '2')
            ).returns(mock_pulp_response(201, { 'Location' => 'Mars' }))
        request.env['HTTP_MOCK_TEST'] = 123
        request.headers['Content-Type'] = 'application/json'
        request.headers['Content-Range'] = 'bytes 500-1000/65989'
        resp = put :finish_upload_blob, params: { repository: repo_name, uuid: uuid }
        assert_equal resp.code, '201'
        assert_equal 'Mars', resp.headers['Location']
      end

      it 'pushes a manifest and indexes content' do
        repo_name = 'test_org/test_product/test_name'
        tag = 'latest'
        @controller.expects(:check_blob_push_org_label).returns(true)
        @controller.expects(:check_blob_push_product_label).returns(true)
        @controller.expects(:check_blob_push_container).returns(true)
        @controller.expects(:create_container_repo_if_needed)
        @controller.expects(:save_push_repo_hrefs).returns(true)
        mock_root_repo = mock('root_repo')
        mock_instance_repo = mock('instance_repo')
        mock_instance_repo.expects(:index_content)
        mock_root_repo.stubs(:library_instance).returns(mock_instance_repo)
        @controller.stubs(:root_repository).returns(mock_root_repo)

        # The content type should be application/vnd.oci.image.manifest.v1+json, but action controller
        # throws a non-existence error since Mime::Type.lookup('application/octet-stream').to_sym is nil.
        Resources::Registry::Proxy.expects(:put).with(
              "/v2/#{repo_name}/manifests/#{tag}",
              '{}',
              has_entries('MOCK-TEST' => 123,
                          'Content-Type' => 'application/json')
            ).returns(mock_pulp_response(201, { 'Location' => 'Mars' }))
        request.env['HTTP_MOCK_TEST'] = 123
        request.headers['Content-Type'] = 'application/json'
        resp = put :push_manifest, params: { repository: repo_name, tag: tag }
        assert_equal 'Mars', resp.headers['Location']
        assert_equal resp.code, '201'
      end

      ['test_org/test_product/test_name', 'id/1/2/test_name'].each do |repo_name|
        it "indexes an accepted manifest pushed to #{repo_name}" do
          @controller.stubs(:registry_authorize).returns(true)
          @controller.stubs(:container_push_prop_validation).returns(true)
          @controller.stubs(:create_container_repo_if_needed)
          @controller.expects(:save_push_repo_hrefs).returns(true)
          instance_repo = mock('instance_repo')
          instance_repo.expects(:index_content)
          @controller.stubs(:root_repository).returns(stub(library_instance: instance_repo))
          Resources::Registry::Proxy.expects(:put).with(
            "/v2/#{repo_name}/manifests/latest", '{}', is_a(Hash)
          ).returns(mock_pulp_response(201, {}))

          put :push_manifest, params: { repository: repo_name, tag: 'latest' }

          assert_response :created
        end
      end

      it 'parses valid blob push properties' do
        path_strings = [
          "/v2/foo/bar/baz/blobs/uploads",
          "/v2/foo/bar/baz/manifests/q",
          "/v2/underscore_org/product-dashed/name_numbered_12/blobs/uploads",
          "/v2/foo/bar/baz/blobs/uploads?qwertyuiop=asdfghjkl",
          "/v2/foo/bar/baz/manifests/additional/directories/after/name",
          "/v2/id/0/0/foo/blobs/uploads",
          "/v2/id/867/5309/foo/blobs/uploads?qwertyuiop=asdfghjkl",
        ]
        results = [
          {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"},
          {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"},
          {valid_format: true, schema: "label", organization: "underscore_org", product: "product-dashed", name: "name_numbered_12"},
          {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"},
          {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"},
          {valid_format: true, schema: "id", organization: "0", product: "0", name: "foo"},
          {valid_format: true, schema: "id", organization: "867", product: "5309", name: "foo"},
        ]
        path_strings.each_index do |i|
          actual_result = @controller.parse_blob_push_props(path_strings[i])

          # checking like this because actual result will contain path strings, etc
          results[i].each do |key, value|
            assert_equal value, actual_result[key]
          end
        end
      end

      it 'rejects invalid blob push properties' do
        path_strings = [
          "/wrong",
          "/v2/wrong",
          "/v2/foo/wrong",
          "/v2/foo/bar/wrong",
          "/v2/foo/bar/baz/wrong",
          "/v2/foo/bar/baz/blobs/",
          "/v2/foo/bar/baz/manifests",
          "/v2/id/",
          "/v2/id/wrong",
          "/v2/id/0/wrong",
          "/v2/id/0/0/wrong",
          "/v2/id/0/0/foo/wrong",
          "/v2/id/0/0/foo/blobs/",
          "/v2/id/0/0/foo/manifests/",
        ]
        path_strings.each do |path_string|
          result = @controller.parse_blob_push_props(path_string)
          refute result[:valid_format]
        end
      end

      it 'renders error on invalid blob properties' do
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_field_syntax({valid_format: false})
      end

      it 'determines correct org with label' do
        mock_org = mock('Organization')
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
        visible = mock('visible_organizations')
        visible.stubs(:where).with("LOWER(label) = LOWER(?)", props[:organization]).returns([mock_org])
        @controller.stubs(:visible_organizations).returns(visible)
        assert @controller.check_blob_push_org_label(props)
        assert_equal mock_org, @controller.instance_variable_get(:@organization)
      end

      it 'determines correct org with id' do
        mock_org = mock('Organization')
        props = {valid_format: true, schema: "id", organization: "0", product: "0", name: "foo"}
        visible = mock('visible_organizations')
        visible.stubs(:find_by_id).with(props[:organization].to_i).returns(mock_org)
        @controller.stubs(:visible_organizations).returns(visible)
        assert @controller.check_blob_push_org_id(props)
        assert_equal mock_org, @controller.instance_variable_get(:@organization)
      end

      it 'rejects missing org label' do
        props = {valid_format: true, schema: "label", product: "bar", name: "baz"}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_org_label(props)
      end

      it 'rejects blank org label' do
        props = {valid_format: true, schema: "label", organization: "", product: "bar", name: "baz"}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_org_label(props)
      end

      it 'rejects ambiguous org label with existing repo' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
        mock_root_repo1 = mock('root_repository')
        mock_root_repo1.stubs(:label).returns(props[:name])
        mock_root_repos1 = mock('root_repositories')
        mock_root_repos1.stubs(:where).with(label: props[:name]).returns([mock_root_repo1])
        mock_prod1 = mock('product')
        mock_prod1.stubs(:root_repositories).returns(mock_root_repos1)
        mock_prod1.stubs(:label).returns(props[:product])
        mock_products1 = mock('products')
        mock_readable1 = mock('readable_products')
        mock_readable1.stubs(:where).with("LOWER(label) = LOWER(?)", props[:product]).returns([mock_prod1])
        mock_products1.stubs(:readable).returns(mock_readable1)
        mock_org1 = mock('Organization')
        mock_org1.stubs(:products).returns(mock_products1)
        mock_org1.stubs(:name).returns(props[:organization])
        mock_org1.stubs(:id).returns(0)
        mock_org1.stubs(:label).returns(props[:organization])
        mock_org2 = mock('Organization')
        visible = mock('visible_organizations')
        visible.stubs(:where).with("LOWER(label) = LOWER(?)", props[:organization]).returns([mock_org1, mock_org2])
        @controller.stubs(:visible_organizations).returns(visible)
        expect_render_podman_error("NAME_INVALID", :conflict)
        refute @controller.check_blob_push_org_label(props)
      end

      it 'rejects ambiguous org label without existing repo' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
        mock_products1 = mock('products')
        mock_readable1 = mock('readable_products')
        mock_readable1.stubs(:where).with("LOWER(label) = LOWER(?)", props[:product]).returns([])
        mock_products1.stubs(:readable).returns(mock_readable1)
        mock_org1 = mock('Organization')
        mock_org1.stubs(:products).returns(mock_products1)
        mock_products2 = mock('products')
        mock_readable2 = mock('readable_products')
        mock_readable2.stubs(:where).with("LOWER(label) = LOWER(?)", props[:product]).returns([])
        mock_products2.stubs(:readable).returns(mock_readable2)
        mock_org2 = mock('Organization')
        mock_org2.stubs(:products).returns(mock_products2)
        visible = mock('visible_organizations')
        visible.stubs(:where).with("LOWER(label) = LOWER(?)", props[:organization]).returns([mock_org1, mock_org2])
        @controller.stubs(:visible_organizations).returns(visible)
        expect_render_podman_error("NAME_INVALID", :conflict)
        refute @controller.check_blob_push_org_label(props)
      end

      it 'rejects org label when no org exists' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
        visible = mock('visible_organizations')
        visible.stubs(:where).with("LOWER(label) = LOWER(?)", props[:organization]).returns([])
        @controller.stubs(:visible_organizations).returns(visible)
        expect_render_podman_error("NAME_UNKNOWN", :not_found)
        refute @controller.check_blob_push_org_label(props)
      end

      it 'rejects missing org id' do
        props = {valid_format: true, schema: "id", product: "0", name: "foo"}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_org_id(props)
      end

      it 'rejects non-integer org id' do
        props = {valid_format: true, schema: "id", organization: "invalid", product: "0", name: "foo"}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_org_id(props)
      end

      it 'rejects org id when no org exists' do
        props = {valid_format: true, schema: "id", organization: "0", product: "0", name: "foo"}
        visible = mock('visible_organizations')
        visible.stubs(:find_by_id).with(props[:organization].to_i).returns(nil)
        @controller.stubs(:visible_organizations).returns(visible)
        expect_render_podman_error("NAME_UNKNOWN", :not_found)
        refute @controller.check_blob_push_org_id(props)
      end

      it 'determines correct prod with label' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
        mock_prod = mock('Product')
        mock_readable = mock('readable_products')
        mock_readable.stubs(:where).with("LOWER(label) = LOWER(?)", props[:product]).returns([mock_prod])
        mock_products = mock('products')
        mock_products.stubs(:readable).returns(mock_readable)
        mock_org = mock('Organization')
        mock_org.stubs(:products).returns(mock_products)
        @controller.instance_variable_set(:@organization, mock_org)

        assert @controller.check_blob_push_product_label(props)
        assert_equal mock_prod, @controller.instance_variable_get(:@product)
      end

      it 'determines correct prod with id' do
        props = {valid_format: true, schema: "id", organization: "0", product: "0", name: "foo"}
        mock_prod = mock('Product')
        mock_readable = mock('readable_products')
        mock_readable.stubs(:find_by_id).with(props[:product].to_i).returns(mock_prod)
        mock_products = mock('products')
        mock_products.stubs(:readable).returns(mock_readable)
        mock_org = mock('Organization')
        mock_org.stubs(:products).returns(mock_products)
        @controller.instance_variable_set(:@organization, mock_org)

        assert @controller.check_blob_push_product_id(props)
        assert_equal mock_prod, @controller.instance_variable_get(:@product)
      end

      it 'rejects missing prod label' do
        props = {valid_format: true, schema: "label", organization: "foo", name: "baz"}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_product_label(props)
      end

      it 'rejects blank prod label' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "", name: "baz"}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_product_label(props)
      end

      it 'rejects ambiguous prod label with existing repo' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
        mock_root_repo1 = mock('root_repository')
        mock_root_repo1.stubs(:label).returns(props[:name])
        mock_root_repos1 = mock('root_repositories')
        mock_root_repos1.stubs(:where).with(label: props[:name]).returns([mock_root_repo1])
        mock_prod1 = mock('Product')
        mock_prod1.stubs(:root_repositories).returns(mock_root_repos1)
        mock_prod1.stubs(:name).returns(props[:product])
        mock_prod1.stubs(:label).returns(props[:product])
        mock_prod1.stubs(:id).returns(0)
        mock_prod2 = mock('Product')
        mock_readable = mock('readable_products')
        mock_readable.stubs(:where).with("LOWER(label) = LOWER(?)", props[:product]).returns([mock_prod1, mock_prod2])
        mock_products = mock('products')
        mock_products.stubs(:readable).returns(mock_readable)
        mock_org = mock('Organization')
        mock_org.stubs(:label).returns(props[:organization])
        mock_org.stubs(:products).returns(mock_products)
        @controller.instance_variable_set(:@organization, mock_org)
        expect_render_podman_error("NAME_INVALID", :conflict)
        refute @controller.check_blob_push_product_label(props)
      end

      it 'rejects ambiguous prod label without existing repo' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
        mock_root_repos1 = mock('root_repositories')
        mock_root_repos1.stubs(:where).with(label: props[:name]).returns([])
        mock_prod1 = mock('Product')
        mock_prod1.stubs(:root_repositories).returns(mock_root_repos1)
        mock_root_repos2 = mock('root_repositories')
        mock_root_repos2.stubs(:where).with(label: props[:name]).returns([])
        mock_prod2 = mock('Product')
        mock_prod2.stubs(:root_repositories).returns(mock_root_repos1)
        mock_readable = mock('readable_products')
        mock_readable.stubs(:where).with("LOWER(label) = LOWER(?)", props[:product]).returns([mock_prod1, mock_prod2])
        mock_products = mock('products')
        mock_products.stubs(:readable).returns(mock_readable)
        mock_org = mock('Organization')
        mock_org.stubs(:label).returns(props[:organization])
        mock_org.stubs(:products).returns(mock_products)
        @controller.instance_variable_set(:@organization, mock_org)
        expect_render_podman_error("NAME_INVALID", :conflict)
        refute @controller.check_blob_push_product_label(props)
      end

      it 'rejects prod label when no prod exists' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
        mock_readable = mock('readable_products')
        mock_readable.stubs(:where).with("LOWER(label) = LOWER(?)", props[:product]).returns([])
        mock_products = mock('products')
        mock_products.stubs(:readable).returns(mock_readable)
        mock_org = mock('Organization')
        mock_org.stubs(:products).returns(mock_products)
        @controller.instance_variable_set(:@organization, mock_org)
        expect_render_podman_error("NAME_UNKNOWN", :not_found)
        refute @controller.check_blob_push_product_label(props)
      end

      it 'rejects missing prod id' do
        props = {valid_format: true, schema: "id", organization: "0", name: "foo"}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_product_id(props)
      end

      it 'rejects non-integer prod id' do
        props = {valid_format: true, schema: "id", organization: "0", product: "invalid", name: "foo"}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_product_id(props)
      end

      it 'rejects prod id when no prod exists' do
        props = {valid_format: true, schema: "id", organization: "0", product: "0", name: "foo"}
        mock_readable = mock('readable_products')
        mock_readable.stubs(:find_by_id).with(props[:product].to_i).returns(nil)
        mock_products = mock('products')
        mock_products.stubs(:readable).returns(mock_readable)
        mock_org = mock('Organization')
        mock_org.stubs(:products).returns(mock_products)
        @controller.instance_variable_set(:@organization, mock_org)
        expect_render_podman_error("NAME_UNKNOWN", :not_found)
        refute @controller.check_blob_push_product_id(props)
      end

      # Unauthorized users must not be able to enumerate organizations and products
      # through differential push-validation errors.
      describe 'push resource enumeration prevention' do
        it 'visible_organizations returns the current users organizations' do
          Organization.expects(:my_organizations).returns(:scoped)
          assert_equal :scoped, @controller.send(:visible_organizations)
        end

        it 'org label lookup is scoped to visible_organizations (not global) and parameterized' do
          props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
          visible = mock('visible_organizations')
          # must be called on the scoped relation, with a parameterized (not interpolated) query
          visible.expects(:where).with("LOWER(label) = LOWER(?)", props[:organization]).returns([])
          @controller.expects(:visible_organizations).returns(visible)
          # global Organization.where must never be used for label lookup
          Organization.expects(:where).never
          expect_render_podman_error("NAME_UNKNOWN", :not_found)
          refute @controller.check_blob_push_org_label(props)
        end

        it 'org id lookup is scoped to visible_organizations (not global)' do
          props = {valid_format: true, schema: "id", organization: "5", product: "6", name: "foo"}
          visible = mock('visible_organizations')
          visible.expects(:find_by_id).with(5).returns(nil)
          @controller.expects(:visible_organizations).returns(visible)
          Organization.expects(:find_by_id).never
          expect_render_podman_error("NAME_UNKNOWN", :not_found)
          refute @controller.check_blob_push_org_id(props)
        end

        it 'product id lookup is scoped to readable products' do
          props = {valid_format: true, schema: "id", organization: "5", product: "6", name: "foo"}
          readable_scope = mock('readable_products')
          readable_scope.expects(:find_by_id).with(6).returns(nil)
          products = mock('products')
          products.expects(:readable).returns(readable_scope)
          mock_org = mock('Organization')
          mock_org.stubs(:products).returns(products)
          @controller.instance_variable_set(:@organization, mock_org)
          expect_render_podman_error("NAME_UNKNOWN", :not_found)
          refute @controller.check_blob_push_product_id(props)
        end

        it 'renders a uniform NAME_UNKNOWN message that does not disclose org vs product' do
          error_expectation = @controller.expects(:render_podman_error).with do |code, message, status|
            code == "NAME_UNKNOWN" &&
              status == :not_found &&
              message !~ /organization/i &&
              message !~ /product/i
          end
          error_expectation.returns(false)
          refute @controller.send(:render_push_name_unknown)
        end
      end

      it 'sets container names correctly with label format' do
        prop_list = [
          {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"},
          {valid_format: true, schema: "label", organization: "default_organization", product: "test_product", name: "test_name"},
          {valid_format: true, schema: "id", organization: "0", product: "0", name: "test_name"},
          {valid_format: true, schema: "id", organization: "867", product: "5309", name: "foo"},
        ]
        prop_list.each do |props|
          mock_root_repo = mock('root_repository')
          mock_root_repo.stubs(:container_push_name_format).returns(props[:schema])
          mock_root_repositories = mock('root_repositories')
          mock_root_repositories.stubs(:where).with(label: props[:name]).returns([mock_root_repo])
          mock_product = mock('Product')
          mock_product.stubs(:root_repositories).returns(mock_root_repositories)
          @controller.instance_variable_set(:@product, mock_product)

          assert @controller.check_blob_push_container(props)
          assert_equal props[:name], @controller.instance_variable_get(:@container_name)
          assert_equal props[:schema], @controller.instance_variable_get(:@container_push_name_format)
          if props[:schema] == "label"
            assert_equal "#{props[:organization]}/#{props[:product]}/#{props[:name]}", @controller.instance_variable_get(:@container_path_input)
          else
            assert_equal "id/#{props[:organization]}/#{props[:product]}/#{props[:name]}", @controller.instance_variable_get(:@container_path_input)
          end
        end
      end

      it 'rejects container when name is missing' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar"}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_container(props)
      end

      it 'rejects container when name is blank' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: ""}
        expect_render_podman_error("NAME_INVALID", :bad_request)
        refute @controller.check_blob_push_container(props)
      end

      it 'rejects containers with mismatching push name format' do
        props = {valid_format: true, schema: "label", organization: "foo", product: "bar", name: "baz"}
        mock_root_repo = mock('root_repository')
        mock_root_repo.stubs(:container_push_name_format).returns("id")
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: props[:name]).returns([mock_root_repo])
        mock_product = mock('Product')
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)
        @controller.instance_variable_set(:@product, mock_product)
        expect_render_podman_error("NAME_INVALID", :conflict)
        refute @controller.check_blob_push_container(props)
      end

      it 'creates a container repo if authorized' do
        container_name = "foo"
        container_push_name = "default_org/test/foo"
        container_push_name_format = "label"
        mock_root_repo = mock('root_repository')
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: container_name).returns([])
        mock_product = mock('Product')
        mock_product.expects(:syncable?).returns(true)
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)
        mock_product.expects(:add_repo).with(
          name: container_name,
          label: container_name,
          download_policy: 'immediate',
          content_type: Repository::DOCKER_TYPE,
          unprotected: true,
          is_container_push: true,
          container_push_name: container_push_name,
          container_push_name_format: container_push_name_format
        ).returns(mock_root_repo)
        @controller.instance_variable_set(:@product, mock_product)
        @controller.instance_variable_set(:@container_name, container_name)
        @controller.instance_variable_set(:@container_path_input, container_push_name)
        @controller.instance_variable_set(:@container_push_name_format, container_push_name_format)
        @controller.expects(:sync_task).with(
          ::Actions::Katello::Repository::CreateContainerPushRoot,
          mock_root_repo,
          container_push_name
        ).returns(true)
        assert @controller.create_container_repo_if_needed
      end

      it 'does not create container repo when unauthorized' do
        container_name = "foo"
        container_push_name = "default_org/test/foo"
        container_push_name_format = "label"
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: container_name).returns([])
        mock_product = mock('Product')
        mock_product.expects(:syncable?).returns(false)
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)
        @controller.instance_variable_set(:@product, mock_product)
        @controller.instance_variable_set(:@container_name, container_name)
        @controller.instance_variable_set(:@container_path_input, container_push_name)
        @controller.instance_variable_set(:@container_push_name_format, container_push_name_format)
        expect_render_podman_error("DENIED", :forbidden)
        refute @controller.create_container_repo_if_needed
      end

      it 'does not create container repo if it already exists' do
        container_name = "foo"
        mock_root_repo = mock('root_repository')
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: container_name).returns([mock_root_repo])
        mock_product = mock('Product')
        mock_product.expects(:syncable?).returns(true)
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)
        mock_product.expects(:add_repo).never
        @controller.instance_variable_set(:@product, mock_product)
        @controller.instance_variable_set(:@container_name, container_name)
        @controller.expects(:sync_task).never
        @controller.create_container_repo_if_needed
      end

      [false, true].each do |existing|
        it "saves regular repository hrefs for #{existing ? 'repeat' : 'initial'} pushes" do
          container_name = "foo"
          container_push_name = "default_org/test/foo"
          latest_version_href = "asdfghjk"
          pulp_repo_href = "/pulp/api/v3/repositories/container/container/repo/"
          pulp_distribution_href = "distribution_href"
          root_id = 8_675_309
          instance_id = ::Katello::RootRepository.find_by(name: 'busybox').library_instance.id
          content_view_id = 2

          # mock the product, root repo, instance repo, content view
          mock_content_view = mock('content_view')
          mock_content_view.stubs(:id).returns(content_view_id)
          mock_instance_repo = mock('library_instance')
          mock_instance_repo.expects(:update!).with(version_href: latest_version_href, version_prn: 'prn:core.repositoryversion:0199cec8-d7d5-794c-ab23-30ee02953c30')
          mock_instance_repo.stubs(:root_id).returns(root_id)
          mock_instance_repo.stubs(:content_view).returns(mock_content_view)
          mock_instance_repo.stubs(:id).returns(instance_id)
          mock_root_repo = mock('root_repository')
          mock_root_repo.stubs(:library_instance).returns(mock_instance_repo)
          mock_root_repo.stubs(:repository_references).returns(existing ? ['existing_reference'] : [])
          mock_root_repositories = mock('root_repositories')
          mock_root_repositories.stubs(:where).with(label: container_name).returns([mock_root_repo])
          mock_product = mock('Product')
          mock_product.stubs(:root_repositories).returns(mock_root_repositories)
          mock_product.expects(:add_repo).never

          # mock the pulp api endpoint
          mock_push_repo_api_response_results = mock('mock_push_repo_api_response_results')
          mock_push_repo_api_response_results.stubs(:latest_version_href).returns(latest_version_href)
          mock_push_repo_api_response_results.stubs(:pulp_href).returns(pulp_repo_href)
          mock_distribution_api_response_results = mock('mock_distribution_api_response_results')
          mock_distribution_api_response_results.stubs(:pulp_href).returns(pulp_distribution_href)
          mock_distribution_api_response_results.stubs(:prn).returns('prn:container.containerdistribution:some-uuid')

          # mock version API response for PRN
          mock_version_response = mock('mock_version_response')
          mock_version_response.stubs(:prn).returns('prn:core.repositoryversion:0199cec8-d7d5-794c-ab23-30ee02953c30')
          mock_repository_versions_api = mock('repository_versions_api')
          mock_repository_versions_api.expects(:read).with(latest_version_href, {fields: 'prn'}).returns(mock_version_response)

          mock_pulp_api = mock('pulp_api')
          mock_pulp_api.expects(:container_push_repo_for_name).with(container_push_name).returns(mock_push_repo_api_response_results)
          mock_pulp_api.expects(:container_push_distribution_for_repository).with(pulp_repo_href).returns(mock_distribution_api_response_results)
          mock_pulp_api.stubs(:repository_versions_api).returns(mock_repository_versions_api)

          # mock the repository reference
          mock_repo_reference = mock('repo_reference')
          mock_repo_reference.expects(:create!).times(existing ? 0 : 1)

          # set up pulp stubs
          mock_pulp_primary = mock('pulp_primary')
          mock_backend_service = mock('backend_service')
          SmartProxy.stubs(:pulp_primary).returns(mock_pulp_primary)
          #::Katello::Pulp3::Repository.expects(:api).with(mock_pulp_primary, ::Katello::Repository::DOCKER_TYPE).returns(mock_repo_api)
          mock_instance_repo.stubs(:backend_service).with(mock_pulp_primary).returns(mock_backend_service)
          mock_backend_service.stubs(:api).returns(mock_pulp_api)
          ::Katello::Pulp3::RepositoryReference.stubs(:where).with(
            root_repository_id: root_id,
            content_view_id: content_view_id,
            repository_href: pulp_repo_href
          ).returns(mock_repo_reference)

          # set up the controller
          @controller.instance_variable_set(:@product, mock_product)
          @controller.instance_variable_set(:@container_name, container_name)
          @controller.instance_variable_set(:@container_path_input, container_push_name)

          assert @controller.save_push_repo_hrefs
        end
      end

      it 'rejects missing root repo on content indexing' do
        container_name = "foo"

        mock_pulp_api = mock('pulp_api')
        mock_instance_repo = mock('instance repo')
        mock_instance_repo.stubs(:backend_service).returns(mock_pulp_api)
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: container_name).returns([])
        mock_product = mock('Product')
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)

        @controller.instance_variable_set(:@product, mock_product)
        @controller.instance_variable_set(:@container_name, container_name)
        expect_render_podman_error("BLOB_UPLOAD_UNKNOWN", :not_found)
        refute @controller.save_push_repo_hrefs
      end

      it 'rejects missing instance repo on content indexing' do
        container_name = "foo"

        mock_root_repo = mock('root_repository')
        mock_root_repo.expects(:library_instance).returns(nil)
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: container_name).returns([mock_root_repo])
        mock_product = mock('Product')
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)

        @controller.instance_variable_set(:@product, mock_product)
        @controller.instance_variable_set(:@container_name, container_name)
        expect_render_podman_error("BLOB_UPLOAD_UNKNOWN", :not_found)
        refute @controller.save_push_repo_hrefs
      end

      it 'rejects missing repo api response on content indexing' do
        container_name = "foo"
        container_push_name = "default_org/test/foo"

        mock_instance_repo = mock('library_instance')
        mock_root_repo = mock('root_repository')
        mock_root_repo.stubs(:library_instance).returns(mock_instance_repo)
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: container_name).returns([mock_root_repo])
        mock_product = mock('Product')
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)

        mock_pulp_api = mock('pulp_api')
        mock_pulp_api.expects(:container_push_repo_for_name).with(container_push_name).returns(nil)

        mock_pulp_primary = mock('pulp_primary')
        SmartProxy.stubs(:pulp_primary).returns(mock_pulp_primary)
        mock_backend_service = mock('backend_service')
        mock_instance_repo.stubs(:backend_service).with(mock_pulp_primary).returns(mock_backend_service)
        mock_backend_service.stubs(:api).returns(mock_pulp_api)

        @controller.instance_variable_set(:@product, mock_product)
        @controller.instance_variable_set(:@container_name, container_name)
        @controller.instance_variable_set(:@container_path_input, container_push_name)
        expect_render_podman_error("BLOB_UPLOAD_UNKNOWN", :not_found)
        refute @controller.save_push_repo_hrefs
      end

      it 'rejects missing pulp_distribution_href on content indexing' do
        container_name = "foo"
        container_push_name = "default_org/test/foo"
        pulp_repo_href = "repo_href"
        latest_version_href = "latest_version_href"

        mock_instance_repo = mock('library_instance')
        mock_root_repo = mock('root_repository')
        mock_root_repo.stubs(:repository_references).returns(['salmon'])
        mock_root_repo.stubs(:library_instance).returns(mock_instance_repo)
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: container_name).returns([mock_root_repo])
        mock_product = mock('Product')
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)

        mock_push_repo_api_response_results = mock('mock_push_repo_api_response_results')
        mock_push_repo_api_response_results.stubs(:latest_version_href).returns(latest_version_href)
        mock_push_repo_api_response_results.stubs(:pulp_href).returns(pulp_repo_href)
        mock_distribution_api_response_results = mock('mock_distribution_api_response_results')
        mock_distribution_api_response_results.stubs(:pulp_href).returns(nil)
        mock_distribution_api_response_results.stubs(:prn).returns('prn:container.containerdistribution:some-uuid')

        # mock version API response for PRN
        mock_version_response = mock('mock_version_response')
        mock_version_response.stubs(:prn).returns('prn:core.repositoryversion:0199cec8-d7d5-794c-ab23-30ee02953c30')
        mock_repository_versions_api = mock('repository_versions_api')
        mock_repository_versions_api.expects(:read).with(latest_version_href, {fields: 'prn'}).returns(mock_version_response)

        mock_pulp_api = mock('pulp_api')
        mock_pulp_api.expects(:container_push_repo_for_name).with(container_push_name).returns(mock_push_repo_api_response_results)
        mock_pulp_api.expects(:container_push_distribution_for_repository).with(pulp_repo_href).returns(mock_distribution_api_response_results)
        mock_pulp_api.stubs(:repository_versions_api).returns(mock_repository_versions_api)

        mock_pulp_primary = mock('pulp_primary')
        SmartProxy.stubs(:pulp_primary).returns(mock_pulp_primary)
        mock_backend_service = mock('backend_service')
        mock_instance_repo.expects(:update!).with(version_href: latest_version_href, version_prn: 'prn:core.repositoryversion:0199cec8-d7d5-794c-ab23-30ee02953c30')
        mock_instance_repo.stubs(:backend_service).with(mock_pulp_primary).returns(mock_backend_service)
        mock_backend_service.stubs(:api).returns(mock_pulp_api)

        @controller.instance_variable_set(:@product, mock_product)
        @controller.instance_variable_set(:@container_name, container_name)
        @controller.instance_variable_set(:@container_path_input, container_push_name)
        expect_render_podman_error("BLOB_UPLOAD_UNKNOWN", :not_found)
        refute @controller.save_push_repo_hrefs
      end

      it 'rejects missing latest_version_href on content indexing' do
        container_name = "foo"
        container_push_name = "default_org/test/foo"
        pulp_repo_href = "repo_href"

        mock_instance_repo = mock('library_instance')
        mock_root_repo = mock('root_repository')
        mock_root_repo.stubs(:library_instance).returns(mock_instance_repo)
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: container_name).returns([mock_root_repo])
        mock_product = mock('Product')
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)

        mock_push_repo_api_response_results = mock('mock_push_repo_api_response_results')
        mock_push_repo_api_response_results.stubs(:latest_version_href).returns(nil)
        mock_push_repo_api_response_results.stubs(:pulp_href).returns(pulp_repo_href)

        mock_pulp_api = mock('pulp_api')
        mock_pulp_api.expects(:container_push_repo_for_name).with(container_push_name).returns(mock_push_repo_api_response_results)

        mock_pulp_primary = mock('pulp_primary')
        SmartProxy.stubs(:pulp_primary).returns(mock_pulp_primary)
        mock_backend_service = mock('backend_service')
        mock_instance_repo.stubs(:backend_service).with(mock_pulp_primary).returns(mock_backend_service)
        mock_backend_service.stubs(:api).returns(mock_pulp_api)

        @controller.instance_variable_set(:@product, mock_product)
        @controller.instance_variable_set(:@container_name, container_name)
        @controller.instance_variable_set(:@container_path_input, container_push_name)
        expect_render_podman_error("BLOB_UPLOAD_UNKNOWN", :not_found)
        refute @controller.save_push_repo_hrefs
      end

      it 'rejects missing pulp_href on content indexing' do
        container_name = "foo"
        container_push_name = "default_org/test/foo"
        latest_version_href = "asdfghjk"

        mock_instance_repo = mock('library_instance')
        mock_root_repo = mock('root_repository')
        mock_root_repo.stubs(:library_instance).returns(mock_instance_repo)
        mock_root_repositories = mock('root_repositories')
        mock_root_repositories.stubs(:where).with(label: container_name).returns([mock_root_repo])
        mock_product = mock('Product')
        mock_product.stubs(:root_repositories).returns(mock_root_repositories)

        mock_push_repo_api_response_results = mock('mock_push_repo_api_response_results')
        mock_push_repo_api_response_results.stubs(:latest_version_href).returns(latest_version_href)
        mock_push_repo_api_response_results.stubs(:pulp_href).returns(nil)

        mock_pulp_api = mock('pulp_api')
        mock_pulp_api.expects(:container_push_repo_for_name).with(container_push_name).returns(mock_push_repo_api_response_results)

        mock_pulp_primary = mock('pulp_primary')
        SmartProxy.stubs(:pulp_primary).returns(mock_pulp_primary)
        mock_backend_service = mock('backend_service')
        mock_instance_repo.stubs(:backend_service).with(mock_pulp_primary).returns(mock_backend_service)
        mock_backend_service.stubs(:api).returns(mock_pulp_api)

        @controller.instance_variable_set(:@product, mock_product)
        @controller.instance_variable_set(:@container_name, container_name)
        @controller.instance_variable_set(:@container_path_input, container_push_name)
        expect_render_podman_error("BLOB_UPLOAD_UNKNOWN", :not_found)
        refute @controller.save_push_repo_hrefs
      end

      def mock_pulp_response(code, headers)
        mock_response = mock
        mock_response.stubs(:code).returns(code)
        mock_response.stubs(:headers).returns(headers)
        mock_response
      end

      def expect_render_podman_error(error_code, error_status)
        error = @controller.expects(:render_podman_error).with do |code, _message, status|
          code == error_code && status == error_status
        end
        error.returns(false)
      end
    end

    describe "static_index" do
      before do
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => katello_content_views(:library_dev_view),
                                   :lifecycle_environment => katello_environments(:library), :organization => @organization)
        @docker_repo.set_container_repository_name
        @docker_repo.save!
        @docker_env_repo.set_container_repository_name
        @docker_env_repo.save!
      end

      it "authenticates with client certificate and sets host" do
        uuid = @host.subscription_facet.uuid

        # Mock certificate authentication
        client_cert = mock('client_cert')
        client_cert.stubs(:uuid).returns(uuid)
        ::Cert::RhsmClient.expects(:new).returns(client_cert)
        @controller.expects(:cert_present?).returns(true)
        @controller.expects(:cert_from_request).returns('cert_data')
        @controller.expects(:authenticate_client).returns(true)

        # Mock readable catalog to return repos the host can access
        Repository.expects(:readable_docker_catalog).with(@host).returns([@docker_repo, @docker_env_repo])

        # Mock Pulp response
        flatpak_response = {
          'Results' => [
            {'Name' => @docker_repo.container_repository_name},
            {'Name' => @docker_env_repo.container_repository_name},
            {'Name' => 'unauthorized_repo'},
          ],
        }.to_json

        Resources::Registry::Proxy.expects(:get).returns(flatpak_response)

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :static_index

        assert_response 200
        body = JSON.parse(response.body)
        # Should only include repos the authenticated host can access
        assert_includes body['Results'].map { |r| r['Name'] }, @docker_repo.container_repository_name
        assert_includes body['Results'].map { |r| r['Name'] }, @docker_env_repo.container_repository_name
        refute_includes body['Results'].map { |r| r['Name'] }, 'unauthorized_repo'
      end

      it "authenticates with basic auth and uses user permissions" do
        # Mock readable catalog to return repos the user can access
        Repository.expects(:readable_docker_catalog).with(nil).returns([@docker_repo, @docker_env_repo])

        # Mock Pulp response
        flatpak_response = {
          'Results' => [
            {'Name' => @docker_repo.container_repository_name},
            {'Name' => @docker_env_repo.container_repository_name},
          ],
        }.to_json

        Resources::Registry::Proxy.expects(:get).returns(flatpak_response)

        # Basic auth is already set up by default in test environment
        get :static_index

        assert_response 200
        body = JSON.parse(response.body)
        assert_equal 2, body['Results'].length
      end

      it "returns repos in unauthorized environments when no cert and no IP match" do
        request.env['REMOTE_ADDR'] = '10.0.0.1'

        @controller.expects(:cert_present?).returns(false)

        Repository.expects(:readable_docker_catalog).with(nil).returns([])

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :static_index

        assert_response 200
        body = JSON.parse(response.body)
        assert_equal 0, body['Results'].length
      end

      it "authenticates with Bearer token" do
        user = User.current
        token = mock('token')
        token.stubs('active?').returns(true)
        token.stubs(:user_id).returns(user.id)

        PersonalAccessToken.expects(:find_by_token).with("valid_token").returns(token)

        # Mock readable catalog
        Repository.expects(:readable_docker_catalog).with(nil).returns([@docker_repo])

        # Mock Pulp response
        flatpak_response = {
          'Results' => [
            {'Name' => @docker_repo.container_repository_name},
          ],
        }.to_json

        Resources::Registry::Proxy.expects(:get).returns(flatpak_response)

        User.current = nil
        session[:user] = nil
        @request.env['HTTP_AUTHORIZATION'] = "Bearer valid_token"

        get :static_index

        assert_response 200
      end

      it "falls back to IP-based host lookup when no auth is provided" do
        # Set up IP-based host lookup (fallback when no auth)
        @host.primary_interface.update!(ip: '192.168.1.100')
        request.env['REMOTE_ADDR'] = '192.168.1.100'

        # Mock readable catalog
        Repository.expects(:readable_docker_catalog).with(@host).returns([@docker_repo, @docker_env_repo])

        # Mock Pulp response
        flatpak_response = {
          'Results' => [
            {'Name' => @docker_repo.container_repository_name},
            {'Name' => @docker_env_repo.container_repository_name},
          ],
        }.to_json

        Resources::Registry::Proxy.expects(:get).returns(flatpak_response)

        # Clear all authentication
        User.current = nil
        session[:user] = nil
        reset_api_credentials
        @request.env.delete('HTTP_AUTHORIZATION')

        get :static_index

        assert_response 200
        body = JSON.parse(response.body)
        assert_equal 2, body['Results'].length
      end

      it "filters repositories based on host permissions" do
        uuid = @host.subscription_facet.uuid

        # Mock certificate authentication
        client_cert = mock('client_cert')
        client_cert.stubs(:uuid).returns(uuid)
        ::Cert::RhsmClient.expects(:new).returns(client_cert)
        @controller.expects(:cert_present?).returns(true)
        @controller.expects(:cert_from_request).returns('cert_data')
        @controller.expects(:authenticate_client).returns(true)

        # Mock readable catalog to only return repos from the host's org
        Repository.expects(:readable_docker_catalog).with(@host).returns([@docker_repo, @docker_env_repo])

        # Mock Pulp response with all repos (including one the host shouldn't access)
        flatpak_response = {
          'Results' => [
            {'Name' => @docker_repo.container_repository_name},
            {'Name' => @docker_env_repo.container_repository_name},
            {'Name' => 'other_org_repo'},
          ],
        }.to_json

        Resources::Registry::Proxy.expects(:get).returns(flatpak_response)

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :static_index

        assert_response 200
        body = JSON.parse(response.body)

        # Should only include repos from the authenticated host's organization
        assert_equal 2, body['Results'].length
        assert_includes body['Results'].map { |r| r['Name'] }, @docker_repo.container_repository_name
        assert_includes body['Results'].map { |r| r['Name'] }, @docker_env_repo.container_repository_name
        refute_includes body['Results'].map { |r| r['Name'] }, 'other_org_repo'
      end
    end
    #rubocop:enable Metrics/BlockLength

    describe "smart-proxy container registry authentication" do
      def setup_smart_proxy(hostname, organizations: [@organization])
        proxy = FactoryBot.create(:smart_proxy, :url => "https://#{hostname}:9090", :container_registry_auth_enabled => true)
        proxy.organizations = organizations
        proxy
      end

      # Simulates a successful Foreman::Controller::SmartProxyAuth#auth_smart_proxy
      # call: real auth_smart_proxy sets @detected_proxy on success, which our
      # controller relies on to scope repository access to the proxy's organizations.
      # authenticate_smart_proxy_certificate only ever calls auth_smart_proxy for
      # SSL requests, so this also simulates the request being SSL.
      def stub_detected_proxy(proxy)
        @request.env['HTTPS'] = 'on'
        @controller.define_singleton_method(:auth_smart_proxy) do |*_args|
          instance_variable_set(:@detected_proxy, proxy)
          true
        end
      end

      it "allows pull via smart-proxy SSL cert with container_registry_auth_enabled" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!

        proxy = setup_smart_proxy('proxy.example.com')

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        manifest = '{"mediaType":"MEDIATYPE"}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})
        Resources::Registry::Proxy.stubs(:get).returns(manifest)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        stub_detected_proxy(proxy)
        get :pull_manifest, params: { repository: @docker_repo.container_repository_name, tag: @tag.name }
        assert_response 200
      ensure
        proxy&.destroy
      end

      it "rejects SSL cert whose hosts do not match any smart-proxy" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        @controller.stubs(:auth_smart_proxy).returns(false)
        get :pull_manifest, params: { repository: @docker_repo.container_repository_name, tag: 'latest' }
        assert_response 401
      end

      it "rejects a matching smart-proxy whose SSL client certificate does not authenticate" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!

        # container_registry_auth_enabled is true, but auth_smart_proxy runs for
        # real (not stubbed) and fails because the test request carries no matching
        # SSL_CLIENT_VERIFY/SSL_CLIENT_S_DN headers, so step 1 (authentication)
        # never succeeds and the container_registry_auth_enabled flag is never checked.
        proxy = setup_smart_proxy('proxy.unmatched.example.com')

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :pull_manifest, params: { repository: @docker_repo.container_repository_name, tag: 'latest' }
        assert_response 401
      ensure
        proxy&.destroy
      end

      it "rejects a non-SSL request even if it matches auth_smart_proxy's reverse-DNS/IP fallback" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!

        # Foreman's auth_smart_proxy falls back to matching the request's remote IP
        # (or its reverse-DNS name) against a proxy's hostname whenever the request
        # itself is not SSL - no client certificate is involved in that fallback at
        # all. A registry-enabled proxy's hostname is deliberately set to the exact
        # IP used below so that, without our request.ssl? guard, this request would
        # be wrongly authenticated as that proxy.
        remote_ip = '198.51.100.5'
        proxy = FactoryBot.create(:smart_proxy, :url => "https://#{remote_ip}:9090", :container_registry_auth_enabled => true)
        proxy.organizations = [@organization]
        Resolv.any_instance.stubs(:getnames).with(remote_ip).returns([])
        @request.env['REMOTE_ADDR'] = remote_ip
        @request.env.delete('HTTPS')

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        get :pull_manifest, params: { repository: @docker_repo.container_repository_name, tag: 'latest' }
        assert_response 401
        refute @controller.send(:smart_proxy_authenticated?)
      ensure
        proxy&.destroy
      end

      it "rejects a proxy that authenticates but has not enabled container registry auth" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!

        proxy = FactoryBot.create(:smart_proxy, :url => "https://proxy.disabled.example.com:9090", :container_registry_auth_enabled => false)

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        # Step 1 (authentication) succeeds: simulate the SSL client cert matching
        # this proxy. Step 2 (authorization) must still reject it because
        # container_registry_auth_enabled is false.
        stub_detected_proxy(proxy)
        get :pull_manifest, params: { repository: @docker_repo.container_repository_name, tag: 'latest' }
        assert_response 401
        # Confirm step 1 (authentication) actually succeeded, so this 401 is proof
        # that step 2 (the container_registry_auth_enabled check) is what rejected
        # the request, not a false pass caused by authentication silently failing.
        assert_equal proxy, @controller.instance_variable_get(:@detected_proxy)
        refute @controller.send(:container_registry_smart_proxy_authenticated?)
      ensure
        proxy&.destroy
      end

      it "rejects request when auth_smart_proxy returns false" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!

        proxy = setup_smart_proxy('proxy.example.com')

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        @controller.stubs(:auth_smart_proxy).returns(false)
        get :pull_manifest, params: { repository: @docker_repo.container_repository_name, tag: 'latest' }
        assert_response 401
      ensure
        proxy&.destroy
      end

      it "rejects a detected smart-proxy that is not assigned to the repository's organization" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!

        other_org = FactoryBot.create(:katello_organization)
        proxy = setup_smart_proxy('proxy.otherorg.example.com', organizations: [other_org])

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        stub_detected_proxy(proxy)
        get :pull_manifest, params: { repository: @docker_repo.container_repository_name, tag: 'latest' }
        # Repository access is scoped to the detected proxy's organizations, so a
        # proxy authenticated for a different organization must not see it.
        assert_response 404
      ensure
        proxy&.destroy
        other_org&.destroy
      end

      it "rejects a cross-organization push even though the smart proxy authenticates" do
        other_org = FactoryBot.create(:katello_organization)
        proxy = setup_smart_proxy('proxy.pushcross.example.com', organizations: [other_org])

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        # The proxy authenticates but is assigned only to other_org. An existing
        # organization outside its scope must look the same as a nonexistent one.
        stub_detected_proxy(proxy)
        @controller.expects(:create_container_repo_if_needed).never
        Resources::Registry::Proxy.expects(:post).never

        repo_name = "#{@organization.label.downcase}/#{@docker_repo.product.label.downcase}/newpush"
        post :start_upload_blob, params: { repository: repo_name }
        assert_response 404
        unassigned_response = response.body
        assert_equal 'NAME_UNKNOWN', JSON.parse(unassigned_response)['errors'].first['code']

        nonexistent_org_label = "missing-org-#{other_org.id}"
        refute ::Organization.where("LOWER(label) = LOWER(?)", nonexistent_org_label).exists?
        nonexistent_repo_name = "#{nonexistent_org_label}/#{@docker_repo.product.label.downcase}/newpush"
        post :start_upload_blob, params: { repository: nonexistent_repo_name }
        assert_response 404
        assert_equal unassigned_response, response.body
      ensure
        proxy&.destroy
        other_org&.destroy
      end

      it "allows a same-organization push when a smart proxy authenticates" do
        proxy = setup_smart_proxy('proxy.samorg.example.com', organizations: [@organization])

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        # The proxy authenticates and has container registry auth enabled, and is
        # assigned to @organization, the target of this push, so
        # authorize_smart_proxy_push_organization must let the request through to
        # create_container_repo_if_needed and on to Pulp.
        stub_detected_proxy(proxy)
        @controller.expects(:create_container_repo_if_needed).returns(true)
        @controller.stubs(:save_push_repo_hrefs).returns(true)
        pulp_response = mock('pulp_response')
        pulp_response.stubs(:code).returns(202)
        pulp_response.stubs(:headers).returns({})
        Resources::Registry::Proxy.stubs(:post).returns(pulp_response)

        repo_name = "#{@organization.label.downcase}/#{@docker_repo.product.label.downcase}/newpush"
        post :start_upload_blob, params: { repository: repo_name }
        assert_response 202
      ensure
        proxy&.destroy
      end

      it "does not affect a normal user push when no smart proxy is involved" do
        setup_controller_defaults_api

        # No smart proxy is authenticated (no matching SSL client cert), so
        # authorize_smart_proxy_push_organization must be a pure pass-through;
        # the normal user's own permissions remain the only gate.
        @controller.expects(:create_container_repo_if_needed).returns(true)
        @controller.stubs(:save_push_repo_hrefs).returns(true)
        pulp_response = mock('pulp_response')
        pulp_response.stubs(:code).returns(202)
        pulp_response.stubs(:headers).returns({})
        Resources::Registry::Proxy.stubs(:post).returns(pulp_response)

        repo_name = "#{@organization.label.downcase}/#{@docker_repo.product.label.downcase}/newpush"
        post :start_upload_blob, params: { repository: repo_name }
        assert_response 202
      end

      it "does not affect a normal authenticated user request when no smart proxy is involved" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!
        @docker_repo.environment.registry_unauthenticated_pull = false
        @docker_repo.environment.save!

        # A regular logged-in user, no SSL client cert at all: auth_smart_proxy runs
        # for real (not stubbed), matches no proxy, so container_registry_smart_proxy_authenticated?
        # is false and authorize_smart_proxy_repository must be a pure pass-through.
        setup_controller_defaults_api

        manifest = '{"mediaType":"MEDIATYPE"}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})
        Resources::Registry::Proxy.stubs(:get).returns(manifest)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        get :pull_manifest, params: { repository: @docker_repo.container_repository_name, tag: @tag.name }
        assert_response 200
      end

      it "does not affect the existing org-level SSL client certificate pull path" do
        @docker_repo.set_container_repository_name
        @docker_repo.save!
        @docker_repo.environment.registry_unauthenticated_pull = false
        @docker_repo.environment.save!

        User.current = nil
        session[:user] = nil
        reset_api_credentials

        # This is the pre-existing org-level client cert mechanism (ssl_client_authorized?),
        # unrelated to smart proxies. It carries SSL_CLIENT_VERIFY/SSL_CLIENT_S_DN headers
        # too, so it must not be mistaken for a smart-proxy certificate: no smart proxy
        # exists that would match, so container_registry_smart_proxy_authenticated? is false.
        request.headers.merge!(HTTP_SSL_CLIENT_VERIFY: 'SUCCESS', HTTP_SSL_CLIENT_S_DN: "O=#{@docker_repo.organization.label}")

        manifest = '{"mediaType":"MEDIATYPE"}'
        manifest.stubs(:headers).returns({docker_content_digest: @digest, content_length: @length, content_type: 'MEDIATYPE'})
        Resources::Registry::Proxy.stubs(:get).returns(manifest)
        DockerMetaTag.stubs(:where).with(id: RepositoryDockerMetaTag.
                                         where(repository_id: @docker_repo.id).
                                         select(:docker_meta_tag_id), name: @tag.name).returns([@tag])

        get :pull_manifest, params: { repository: @docker_repo.container_repository_name, tag: @tag.name }
        assert_response 200
      end
    end
  end
end
