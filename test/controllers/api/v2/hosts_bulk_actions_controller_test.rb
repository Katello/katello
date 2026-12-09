# encoding: utf-8

require "katello_test_helper"

module Katello
  # rubocop:disable Metrics/ClassLength
  class Api::V2::HostsBulkActionsControllerTest < ActionController::TestCase
    include Support::ForemanTasks::Task

    def permissions
      @view_permission = :view_hosts
      @update_permission = :edit_hosts
      @destroy_permission = :destroy_hosts
    end

    def models
      @view = katello_content_views(:library_view)

      @view_2 = katello_content_views(:acme_default)
      @library = katello_environments(:library)

      @host1 = FactoryBot.create(:host, :with_subscription, :with_content, :organization => @view.organization, :content_view => @view, :lifecycle_environment => @library)
      @host2 = FactoryBot.create(:host, :with_subscription, :with_content, :organization => @view.organization, :content_view => @view, :lifecycle_environment => @library)
      @host_ids = [@host1.id, @host2.id]
      @host_names = [@host1.name, @host2.name]

      @org = @view.organization
      @host_collection1 = katello_host_collections(:simple_host_collection)
      @host_collection1.hosts << @host1
      @host_collection2 = katello_host_collections(:another_simple_host_collection)
    end

    let(:host_one_trace) do
      Katello::HostTracer.create!(host: @host1, application: 'kernel', app_type: 'static', helper: 'reboot the system')
    end

    let(:host_two_trace) do
      Katello::HostTracer.create!(host: @host2, application: 'dbus', app_type: 'static', helper: 'reboot the system')
    end

    def setup
      setup_controller_defaults_api
      login_user(User.find(users(:admin).id))
      @request.env['HTTP_ACCEPT'] = 'application/json'

      setup_foreman_routes
      permissions
      models
    end

    def test_add_host_collection
      assert_equal 1, @host1.host_collections.count # system initially has simple_host_collection
      put :bulk_add_host_collections, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :host_collection_ids => [@host_collection1.id, @host_collection2.id] }

      assert_response :success
      results = JSON.parse(response.body)
      assert_equal 2, @host1.host_collections.count
      assert_includes results['displayMessages'], "Added 1 host(s) to host collection #{@host_collection1.name}."
      assert_includes results['displayMessages'], "Added 2 host(s) to host collection #{@host_collection2.name}."
    end

    def test_remove_host_collection
      assert_equal 1, @host1.host_collections.count # system initially has simple_host_collection
      put :bulk_remove_host_collections, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :host_collection_ids => [@host_collection1.id, @host_collection2.id] }

      assert_response :success
      results = JSON.parse(response.body)
      assert_equal 0, @host1.host_collections.count
      assert_includes results['displayMessages'], "Removed 1 host(s) from host collection #{@host_collection1.name}."
      assert_includes results['displayMessages'], "Removed 0 host(s) from host collection #{@host_collection2.name}."
    end

    def test_destroy_hosts
      assert_async_task(::Actions::BulkAction) do |action_class, hosts|
        assert_equal action_class, ::Actions::Katello::Host::Destroy
        assert_includes hosts, @host1
        assert_includes hosts, @host2
      end

      put :destroy_hosts, params: { :included => {:ids => @host_ids}, :organization_id => @org.id }
      assert_response :success
    end

    def test_content_view_environment
      assert_async_task(::Actions::BulkAction) do |action_class, hosts, view_id, library_id|
        assert_equal action_class, ::Actions::Katello::Host::UpdateContentView
        assert_includes hosts, @host1
        assert_includes hosts, @host2
        assert_equal @view_2.id, view_id
        assert_equal @library.id, library_id
      end

      put :environment_content_view, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :environment_id => @library.id, :content_view_id => @view_2.id }

      assert_response :success
      body = JSON.parse(response.body)
      assert body.key?('id'), "Response should include task id for redirect to /foreman_tasks/tasks/:id"
    end

    def test_assign_content_view_environments_single_content_view_environment
      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: @library.id)

      # Stub Candlepin calls that happen during content facet save
      ::Host::Managed.any_instance.stubs(:update_candlepin_associations)

      put :assign_content_view_environments, params: {
        :included => {:ids => @host_ids},
        :organization_id => @org.id,
        :content_view_environment_ids => [content_view_env.id],
      }

      assert_response :success
      body = JSON.parse(response.body)
      assert_includes body['message'], 'Updated content view environments'
      assert_includes body['message'], '2 hosts'

      # Verify hosts were updated
      @host1.reload
      @host2.reload
      assert_equal 1, @host1.content_facet.content_view_environments.size
      assert_equal @view_2.id, @host1.content_facet.content_view_environments.first.content_view_id
      assert_equal @library.id, @host1.content_facet.content_view_environments.first.environment_id
      assert_equal 1, @host2.content_facet.content_view_environments.size
      assert_equal @view_2.id, @host2.content_facet.content_view_environments.first.content_view_id
      assert_equal @library.id, @host2.content_facet.content_view_environments.first.environment_id
    end

    def test_assign_content_view_environments_multiple_content_view_environments
      dev_env = katello_environments(:dev)
      content_view_env1 = Katello::ContentViewEnvironment.find_by(content_view_id: @view.id, environment_id: @library.id)
      content_view_env2 = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: dev_env.id)

      # Stub Candlepin calls that happen during content facet save
      ::Host::Managed.any_instance.stubs(:update_candlepin_associations)

      put :assign_content_view_environments, params: {
        :included => {:ids => @host_ids},
        :organization_id => @org.id,
        :content_view_environment_ids => [content_view_env1.id, content_view_env2.id],
      }

      assert_response :success
      body = JSON.parse(response.body)
      assert_includes body['message'], 'Updated content view environments'
      assert_includes body['message'], '2 hosts'

      # Verify hosts were updated with multiple content view environments
      @host1.reload
      @host2.reload
      assert_equal 2, @host1.content_facet.content_view_environments.size
      assert_equal 2, @host2.content_facet.content_view_environments.size

      # Verify the content view environments are correct (order matters!)
      assert_equal @view.id, @host1.content_facet.content_view_environments.first.content_view_id
      assert_equal @library.id, @host1.content_facet.content_view_environments.first.environment_id
      assert_equal @view_2.id, @host1.content_facet.content_view_environments.second.content_view_id
      assert_equal dev_env.id, @host1.content_facet.content_view_environments.second.environment_id
    end

    def test_assign_content_view_environments_singular_message
      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: @library.id)

      # Stub Candlepin calls that happen during content facet save
      ::Host::Managed.any_instance.stubs(:update_candlepin_associations)

      put :assign_content_view_environments, params: {
        :included => {:ids => [@host1.id]},
        :organization_id => @org.id,
        :content_view_environment_ids => [content_view_env.id],
      }

      assert_response :success
      body = JSON.parse(response.body)
      # Verify singular form is used for 1 host
      assert_includes body['message'], 'Updated content view environments'
      assert_includes body['message'], '1 host'
      refute_includes body['message'], '1 hosts'
    end

    def test_assign_content_view_environments_missing_params
      put :assign_content_view_environments, params: {
        :included => {:ids => @host_ids},
        :organization_id => @org.id,
      }

      assert_response :unprocessable_entity
      body = JSON.parse(response.body)
      assert_includes body['message'], 'content_view_environments or content_view_environment_ids must be provided'
    end

    def test_assign_content_view_environments_invalid_content_view_environment
      put :assign_content_view_environments, params: {
        :included => {:ids => @host_ids},
        :organization_id => @org.id,
        :content_view_environment_ids => [99_999],
      }

      assert_response :unprocessable_entity
      body = JSON.parse(response.body)
      assert_includes body['message'], 'No content view environments found with ids'
    end

    def test_assign_content_view_environments_permissions
      good_perms = [[@update_permission, :edit_lifecycle_environments, :edit_content_views]]
      bad_perms = [@view_permission, @destroy_permission]
      allow_restricted_user_to_see_host

      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view.id, environment_id: @library.id)

      assert_protected_action(:assign_content_view_environments, good_perms, bad_perms) do
        put :assign_content_view_environments, params: {
          :included => {:ids => @host_ids},
          :organization_id => @org.id,
          :content_view_environment_ids => [content_view_env.id],
        }
      end
    end

    def test_assign_content_view_environments_skips_unregistered_host
      # Create a host without a content facet (simulating an unregistered host)
      unregistered_host = FactoryBot.create(:host, :managed, organization: @org)
      unregistered_host.content_facet&.destroy # Ensure no content facet

      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: @library.id)

      # Stub Candlepin calls that happen during content facet save
      ::Host::Managed.any_instance.stubs(:update_candlepin_associations)

      # Mix registered and unregistered hosts
      put :assign_content_view_environments, params: {
        :included => {:ids => [@host1.id, unregistered_host.id]},
        :organization_id => @org.id,
        :content_view_environment_ids => [content_view_env.id],
      }

      assert_response :success
      body = JSON.parse(response.body)
      # Should process 1 registered host and skip 1 unregistered
      assert_includes body['message'], 'Updated content view environments for 1 host'
      assert_includes body['warningMessage'], 'Skipped 1 unregistered host'

      # Verify registered host was updated
      @host1.reload
      assert_equal 1, @host1.content_facet.content_view_environments.size
      assert_equal @view_2.id, @host1.content_facet.content_view_environments.first.content_view_id
    end

    def test_assign_content_view_environments_skips_multiple_unregistered_hosts
      # Create multiple unregistered hosts
      unregistered_host1 = FactoryBot.create(:host, :managed, organization: @org)
      unregistered_host1.content_facet&.destroy
      unregistered_host2 = FactoryBot.create(:host, :managed, organization: @org)
      unregistered_host2.content_facet&.destroy

      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: @library.id)

      # Stub Candlepin calls that happen during content facet save
      ::Host::Managed.any_instance.stubs(:update_candlepin_associations)

      # Mix registered and unregistered hosts
      put :assign_content_view_environments, params: {
        :included => {:ids => [@host1.id, @host2.id, unregistered_host1.id, unregistered_host2.id]},
        :organization_id => @org.id,
        :content_view_environment_ids => [content_view_env.id],
      }

      assert_response :success
      body = JSON.parse(response.body)
      # Should process 2 registered hosts and skip 2 unregistered
      assert_includes body['message'], 'Updated content view environments for 2 hosts'
      assert_includes body['warningMessage'], 'Skipped 2 unregistered hosts'

      # Verify registered hosts were updated
      @host1.reload
      @host2.reload
      assert_equal 1, @host1.content_facet.content_view_environments.size
      assert_equal 1, @host2.content_facet.content_view_environments.size
    end

    def test_assign_content_view_environments_with_labels
      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: @library.id)

      # Stub Candlepin calls
      ::Host::Managed.any_instance.stubs(:update_candlepin_associations)

      put :assign_content_view_environments, params: {
        :included => {:ids => @host_ids},
        :organization_id => @org.id,
        :content_view_environments => [content_view_env.label],
      }

      assert_response :success
      body = JSON.parse(response.body)
      assert_includes body['message'], 'Updated content view environments'

      # Verify hosts were updated
      @host1.reload
      assert_equal 1, @host1.content_facet.content_view_environments.size
      assert_equal @view_2.id, @host1.content_facet.content_view_environments.first.content_view_id
      assert_equal @library.id, @host1.content_facet.content_view_environments.first.environment_id
    end

    def test_system_purpose
      host_service_level = 'Standard'
      host_purpose_role = 'Red Hat Enterprise Linux Server'
      host_purpose_usage = 'Production'

      assert_async_task(::Actions::BulkAction) do |action_class, hosts, service_level_param, purpose_role_param, purpose_usage_param|
        assert_equal action_class, ::Actions::Katello::Host::UpdateSystemPurpose
        assert_includes hosts, @host1
        assert_includes hosts, @host2
        assert_equal host_service_level, service_level_param
        assert_equal host_purpose_role, purpose_role_param
        assert_equal host_purpose_usage, purpose_usage_param
      end

      put :system_purpose, params: { :included => {:ids => @host_ids}, :service_level => host_service_level, :purpose_role => host_purpose_role,
                                     :purpose_usage => host_purpose_usage}

      assert_response :success
      body = JSON.parse(response.body)
      assert body.key?('id'), "Response should include task id for redirect to /foreman_tasks/tasks/:id"
    end

    def test_system_purpose_permission
      good_perms = [@update_permission]
      bad_perms = [@view_permission, @destroy_permission]
      allow_restricted_user_to_see_host

      host_service_level = 'Standard'
      host_purpose_usage = 'Production'
      host_purpose_role = 'Red Hat Enterprise Linux Server'

      assert_protected_action(:release_version, good_perms, bad_perms) do
        put :system_purpose, params: { :included => {:ids => @host_ids}, :service_level => host_service_level, :purpose_role => host_purpose_role,
                                       :purpose_usage => host_purpose_usage}
      end
    end

    def test_release_version
      release_version = "7.2"
      assert_async_task(::Actions::BulkAction) do |action_class, hosts, release_version_param|
        assert_equal action_class, ::Actions::Katello::Host::UpdateReleaseVersion
        assert_includes hosts, @host1
        assert_includes hosts, @host2
        assert_equal release_version, release_version_param
      end

      put :release_version, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :release_version => release_version }

      assert_response :success
    end

    def test_release_version_permission
      good_perms = [@update_permission]
      bad_perms = [@view_permission, @destroy_permission]
      allow_restricted_user_to_see_host

      assert_protected_action(:release_version, good_perms, bad_perms) do
        put :release_version, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :release_version => "7.2" }
      end
    end

    def allow_restricted_user_to_see_host
      users(:restricted).update_attribute(:organizations, [@org])
      users(:restricted).update_attribute(:locations, [@host1.location, @host2.location].uniq)
    end

    def test_bulk_add_host_collections_permissions
      good_perms = [[@update_permission, :edit_host_collections]]
      bad_perms = [@view_permission, @destroy_permission]
      allow_restricted_user_to_see_host

      assert_protected_action(:bulk_add_host_collections, good_perms, bad_perms) do
        put :bulk_add_host_collections, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :host_collection_ids => [@host_collection1.id, @host_collection2.id] }
      end
    end

    def test_bulk_remove_host_collections_permissions
      good_perms = [[@update_permission, :edit_host_collections]]
      bad_perms = [@view_permission, @destroy_permission]
      allow_restricted_user_to_see_host
      assert_protected_action(:bulk_remove_host_collections, good_perms, bad_perms) do
        put :bulk_remove_host_collections, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :host_collection_ids => [@host_collection1.id, @host_collection2.id] }
      end
    end

    def test_destroy_hosts_permissions
      allow_restricted_user_to_see_host
      good_perms = [@destroy_permission]
      bad_perms = [@view_permission, @update_permission]

      assert_protected_action(:destroy_hosts, good_perms, bad_perms) do
        put :destroy_hosts, params: { :included => {:ids => @host_ids}, :organization_id => @org.id }
      end
    end

    def test_environment_content_view_permission
      good_perms = [[@update_permission, :edit_lifecycle_environments, :edit_content_views]]
      bad_perms = [@view_permission, @destroy_permission]
      allow_restricted_user_to_see_host

      assert_protected_action(:environment_content_view, good_perms, bad_perms) do
        put :environment_content_view, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :environment_id => @library.id, :content_view_id => @view.id }
      end
    end

    def test_applicable_errata
      @view_repo = Katello::Repository.find(katello_repositories(:rhel_6_x86_64_library_view_1).id)
      @host1.content_facet.applicable_errata = @view_repo.errata

      # Get all applicable errata
      applicable = @host1.content_facet.applicable_errata

      # Verify some are not installable (not in bound repos)
      non_installable = applicable - @host1.content_facet.installable_errata
      assert non_installable.any?

      post :applicable_errata, params: { :included => {:ids => [@host1.id]}, :organization_id => @org.id }
      assert_response :success

      response_body = JSON.parse(response.body)
      errata_ids = response_body['results'].map { |e| e['errata_id'] }

      # Verify applicable_errata returns ALL applicable errata
      expected_ids = applicable.pluck(:errata_id)
      assert_equal expected_ids.sort, errata_ids.sort
    end

    def test_installable_errata
      @view_repo = Katello::Repository.find(katello_repositories(:rhel_6_x86_64_library_view_1).id)
      @host1.content_facet.applicable_errata = @view_repo.errata
      @host1.content_facet.bound_repositories << @view_repo

      # Get errata that are both applicable AND installable (in bound repos)
      installable = @host1.content_facet.installable_errata

      assert installable.any?

      post :installable_errata, params: { :included => {:ids => [@host1.id]}, :organization_id => @org.id }
      assert_response :success

      response_body = JSON.parse(response.body)
      errata_ids = response_body['results'].map { |e| e['errata_id'] }

      # Verify installable_errata returns ONLY installable errata (in bound repos)
      expected_ids = installable.pluck(:errata_id)
      assert_equal expected_ids.sort, errata_ids.sort
    end

    # rubocop:disable Metrics/AbcSize
    def test_applicable_and_installable_errata_hosts
      @view_repo = Katello::Repository.find(katello_repositories(:rhel_6_x86_64_library_view_1).id)
      erratum = @view_repo.errata.first
      assert erratum

      # Make erratum applicable to BOTH hosts by creating ContentFacetErratum records
      Katello::ContentFacetErratum.create!(content_facet_id: @host1.content_facet.id, erratum_id: erratum.id)
      Katello::ContentFacetErratum.create!(content_facet_id: @host2.content_facet.id, erratum_id: erratum.id)

      # Make erratum installable ONLY for host2 by binding its repository
      Katello::ContentFacetRepository.create!(content_facet_id: @host2.content_facet.id, repository_id: @view_repo.id)

      # Test applicable_errata endpoint
      post :applicable_errata, params: { :included => {:ids => [@host1.id, @host2.id]}, :organization_id => @org.id }
      assert_response :success

      applicable_response = JSON.parse(response.body)
      applicable_erratum = applicable_response['results'].find { |e| e['errata_id'] == erratum.errata_id }
      assert applicable_erratum

      # Verify applicable_hosts includes BOTH hosts
      applicable_host_ids = applicable_erratum['applicable_hosts'].map { |h| h['id'] }
      assert_includes applicable_host_ids, @host1.content_facet.id
      assert_includes applicable_host_ids, @host2.content_facet.id

      # Test installable_errata endpoint
      post :installable_errata, params: { :included => {:ids => [@host1.id, @host2.id]}, :organization_id => @org.id }
      assert_response :success

      installable_response = JSON.parse(response.body)
      installable_erratum = installable_response['results'].find { |e| e['errata_id'] == erratum.errata_id }

      if installable_erratum
        # Verify installable_hosts field includes ONLY host2 (installable), NOT host1
        installable_host_ids = installable_erratum['applicable_hosts'].map { |h| h['id'] }
        refute_includes installable_host_ids, @host1.content_facet.id
        assert_includes installable_host_ids, @host2.content_facet.id
      end
    end

    def test_available_incremental_updates_skips_content_view_without_errata
      ::Host::Managed.any_instance.stubs(:update_candlepin_associations)
      needed = katello_content_view_environments(:library_view_version_1_dev)
      unrelated = katello_content_view_environments(:library_default_view_environment)
      @host1.content_facet.content_view_environments = [needed, unrelated]

      ::Katello::Host::ContentFacet.expects(:with_non_installable_errata).returns(
        ::Katello::Host::ContentFacet.where(:id => @host1.content_facet.id)
      )

      post :available_incremental_updates, params: { :included => {:ids => [@host1.id]}, :organization_id => @org.id, :errata_ids => [katello_errata(:security).errata_id] }

      assert_response :success
      version_ids = JSON.parse(response.body).map { |item| item['content_view_version']['id'] }
      assert_includes version_ids, needed.content_view_version_id
      refute_includes version_ids, unrelated.content_view_version_id
    end

    def test_available_incremental_updates
      ContentViewVersion.any_instance.stubs(:content_counts).returns(
                     :package_count => 0, :errata_count => 0, :puppet_module_count => 0)

      @view_repo = Katello::Repository.find(katello_repositories(:rhel_6_x86_64_library_view_1).id)

      @host1.content_facet.applicable_errata = @view_repo.errata

      @cv = katello_content_views(:library_dev_view)
      @env = katello_environments(:dev)

      unavailable = @host1.content_facet.applicable_errata -
          @host1.content_facet.installable_errata(@env, @cv)
      @missing_erratum = unavailable.first

      assert @missing_erratum
      post :available_incremental_updates, params: { :included => {:ids => [@host1.id]}, :organization_id => @org.id, :errata_ids => [@missing_erratum.errata_id] }
      assert_response :success
    end

    def test_incremental_updates_no_ids
      post :available_incremental_updates, params: { :included => {:ids => [@host1.id]}, :organization_id => @org.id }
      assert_response :bad_request
    end

    def test_subscription_permissions
      good_perms = [@update_permission]
      bad_perms = [@view_permission, @destroy_permission]
      allow_restricted_user_to_see_host

      assert_protected_action(:content_overrides, good_perms, bad_perms) do
        put :content_overrides, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :content_overrides => [{:content_label => 'some-content', :value => 1}] }
      end
    end

    def test_content_overrides
      expected_content_overrides = [{:content_label => 'some-content', :value => 1},
                                    {:content_label => 'some-content2', :value => "default"}]
      expected_content_labels = expected_content_overrides.map { |override| override[:content_label] }
      expected_values = ["1", nil]

      assert_async_task(::Actions::BulkAction) do |action_class, hosts, content_overrides|
        assert_equal action_class, ::Actions::Katello::Host::UpdateContentOverrides
        assert_includes hosts, @host1
        assert_includes hosts, @host2
        assert_equal expected_content_overrides.size, content_overrides.size
        assert_equal expected_content_labels, content_overrides.map(&:content_label)
        assert_equal expected_values, content_overrides.map(&:value)
      end
      put :content_overrides, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :content_overrides => expected_content_overrides }
      assert_response :success
    end

    def test_module_streams
      post :module_streams, params: {
        included: {:ids => @host_ids},
        organization_id: @org.id,
        host_collection_ids: [@host_collection1.id, @host_collection2.id],
      }

      assert_response :success
    end

    def test_get_host_traces
      host_one_trace
      host_two_trace

      post :traces, params: {
        organization_id: @org.id,
        included: {:ids => @host_ids},
      }

      assert_response :success

      response_body = JSON.parse(response.body)
      assert_equal 2, response_body['total']
      assert_equal 'kernel', response_body['results'].first['application']
      assert_equal 'dbus', response_body['results'].last['application']
      assert_equal @host_names.first, response_body['results'].first['host']
      assert_equal @host_names.last, response_body['results'].last['host']
    end

    def test_resolve_traces
      job_invocation = {"description" => "Restart Services", "id" => 1, "job_category" => "Katello"}

      Katello::HostTraceManager.expects(:resolve_traces).with([host_one_trace]).returns([job_invocation])

      put :resolve_traces, params: { :included => {:ids => [@host1.id]}, :organization_id => @org.id, :trace_ids => [host_one_trace.id] }

      assert_response :success

      body = JSON.parse(response.body)

      assert_equal [job_invocation], body
    end

    def test_resolve_traces_with_search
      job_invocation = {"description" => "Restart Services", "id" => 1, "job_category" => "Katello"}

      Katello::HostTraceManager.expects(:resolve_traces).returns([job_invocation])

      put :resolve_traces, params: { :included => {:ids => [@host1.id]}, :organization_id => @org.id, :trace_search => "id ^ (#{host_one_trace.id})" }

      assert_response :success

      body = JSON.parse(response.body)

      assert_equal [job_invocation], body
    end

    def test_resolve_traces_with_empty_search
      job_invocation = {"description" => "Restart Services", "id" => 1, "job_category" => "Katello"}
      host_one_trace
      host_two_trace

      Katello::HostTraceManager.expects(:resolve_traces).returns([job_invocation])

      put :resolve_traces, params: { :included => {:ids => @host_ids}, :organization_id => @org.id, :trace_search => "" }

      assert_response :success

      body = JSON.parse(response.body)

      assert_equal [job_invocation], body
    end

    def test_resolve_traces_without_params
      put :resolve_traces, params: { :included => {:ids => [@host1.id]}, :organization_id => @org.id }

      assert_response :bad_request

      body = JSON.parse(response.body)

      assert_includes body['message'], 'Either trace_search or trace_ids must be provided'
    end

    def test_resolve_traces_permission
      good_perms = [@update_permission]
      bad_perms = [@view_permission, @destroy_permission]
      allow_restricted_user_to_see_host
      host_one_trace

      assert_protected_action(:resolve_traces, good_perms, bad_perms) do
        put :resolve_traces, params: { :included => {:ids => [@host1.id]}, :organization_id => @org.id, :trace_ids => [host_one_trace.id] }
      end
    end

    #
    # Change host content source tests
    #

    def test_change_content_source
      prepare_certificates
      host = FactoryBot.create(:host, :with_content, content_view: katello_environments(:library).content_views.first,
                                                     lifecycle_environment: katello_environments(:library),
                                                     content_source: FactoryBot.create(:smart_proxy, :with_pulp3))

      dev_env = katello_environments(:dev)
      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: dev_env.id)
      content_source = FactoryBot.create(:smart_proxy, :with_pulp3)

      # Stub Candlepin API calls but ensure content_facet is saved
      ::Katello::Resources::Candlepin::Consumer.stubs(:update)

      put :change_content_source, params: { content_view_environment_ids: [content_view_env.id],
                                            content_source_id: content_source.id,
                                            host_ids: [host.id] }
      assert_response :success

      host.reload
      host.content_facet.reload
      assert_equal dev_env, host.single_lifecycle_environment
      assert_equal @view_2, host.single_content_view
      assert_equal content_source.id, host.content_facet.content_source_id

      assert_includes @response.body, "Configure subscription-manager"
      assert_includes @response.body, content_source.pulp_content_url.to_s
    end

    def test_change_content_source_multiple_content_view_environments
      prepare_certificates
      host = FactoryBot.create(:host, :with_content, content_view: katello_environments(:library).content_views.first,
                                                     lifecycle_environment: katello_environments(:library),
                                                     content_source: FactoryBot.create(:smart_proxy, :with_pulp3))

      dev_env = katello_environments(:dev)
      content_view_env1 = Katello::ContentViewEnvironment.find_by(content_view_id: @view.id, environment_id: @library.id)
      content_view_env2 = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: dev_env.id)
      content_source = FactoryBot.create(:smart_proxy, :with_pulp3)

      # Stub Candlepin API calls but ensure content_facet is saved
      ::Katello::Resources::Candlepin::Consumer.stubs(:update)

      put :change_content_source, params: { content_view_environment_ids: [content_view_env1.id, content_view_env2.id],
                                            content_source_id: content_source.id,
                                            host_ids: [host.id] }
      assert_response :success

      host.reload
      host.content_facet.reload
      assert_equal content_source.id, host.content_facet.content_source_id

      # Verify the host has both content view environments
      assert_equal 2, host.content_facet.content_view_environments.size
      assert_equal @view.id, host.content_facet.content_view_environments.first.content_view_id
      assert_equal @library.id, host.content_facet.content_view_environments.first.environment_id
      assert_equal @view_2.id, host.content_facet.content_view_environments.second.content_view_id
      assert_equal dev_env.id, host.content_facet.content_view_environments.second.environment_id

      assert_includes @response.body, "Configure subscription-manager"
      assert_includes @response.body, content_source.pulp_content_url.to_s
    end

    def test_change_cs_ignored_hosts
      prepare_certificates
      host = FactoryBot.create(:host, :with_content, content_view: katello_environments(:library).content_views.first,
                                                     lifecycle_environment: katello_environments(:library),
                                                     content_source: FactoryBot.create(:smart_proxy, :with_pulp3))

      host2 = FactoryBot.create(:host)
      dev_env = katello_environments(:dev)
      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: dev_env.id)
      content_source = FactoryBot.create(:smart_proxy, :with_pulp3)

      # Stub Candlepin API calls but ensure content_facet is saved
      ::Katello::Resources::Candlepin::Consumer.stubs(:update)

      put :change_content_source, params: { content_view_environment_ids: [content_view_env.id],
                                            content_source_id: content_source.id,
                                            host_ids: [host.id] }
      assert_response :success
      refute host2.reload.content_facet
    end

    def test_change_cs_no_hosts
      put :change_content_source
      assert_response :not_found
    end

    def test_change_cs_missing_content_view_environments
      put :change_content_source, params: { content_source_id: FactoryBot.create(:smart_proxy).id,
                                            host_ids: ::Host.all.map(&:id).to_a }
      assert_response :unprocessable_entity
      assert_includes @response.body, "Either content_view_environments or content_view_environment_ids must be provided"
    end

    def test_change_cs_content_view_environment_not_found
      put :change_content_source, params: { content_view_environments: ['invalid/label'],
                                            content_source_id: FactoryBot.create(:smart_proxy).id,
                                            host_ids: ::Host.all.map(&:id).to_a }
      assert_response :unprocessable_entity
      assert_includes @response.body, "No content view environments found"
    end

    def test_change_cs_content_source_not_found
      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: @library.id)

      put :change_content_source, params: { content_view_environment_ids: [content_view_env.id],
                                            content_source_id: 0,
                                            host_ids: ::Host.all.map(&:id).to_a }
      assert_response :not_found
    end

    def test_change_cs_multiple_organizations
      prepare_certificates
      org2 = FactoryBot.create(:organization)
      host1 = FactoryBot.create(:host, :with_content, content_view: katello_environments(:library).content_views.first,
                                                      lifecycle_environment: katello_environments(:library),
                                                      content_source: FactoryBot.create(:smart_proxy, :with_pulp3))
      host2 = FactoryBot.create(:host, :with_content, organization: org2,
                                                      content_source: FactoryBot.create(:smart_proxy, :with_pulp3))

      content_view_env = Katello::ContentViewEnvironment.find_by(content_view_id: @view_2.id, environment_id: @library.id)
      content_source = FactoryBot.create(:smart_proxy, :with_pulp3)

      put :change_content_source, params: { content_view_environment_ids: [content_view_env.id],
                                            content_source_id: content_source.id,
                                            host_ids: [host1.id, host2.id] }
      assert_response :unprocessable_entity
      assert_includes @response.body, "All hosts must belong to the same organization"
    end

    private

    def prepare_certificates
      cert_path = Rails.root.join('test/static_fixtures/certificates/example.com.crt')
      Setting[:server_ca_file] = cert_path
      Setting[:ssl_ca_file] = cert_path
      Setting[:foreman_url] = 'https://foreman.example.com'
    end
  end
end
