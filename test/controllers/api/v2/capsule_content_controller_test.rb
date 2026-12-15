# encoding: utf-8

require "katello_test_helper"

module Katello
  class Api::V2::CapsuleContentControllerTest < ActionController::TestCase
    include Support::CapsuleSupport
    include Support::ForemanTasks::Task

    def setup
      setup_controller_defaults_api
      @repository = katello_repositories(:fedora_17_unpublished)
      @library_dev_view = ContentView.find(katello_content_views(:library_dev_view).id)
    end

    def allowed_perms
      [[:view_capsule_content, :manage_capsule_content]]
    end

    def view_allowed_perms
      [:view_capsule_content]
    end

    def denied_perms
      []
    end

    def environment
      @environment ||= katello_environments(:library)
    end

    def test_lifecycle_environments
      get :lifecycle_environments, params: { :id => proxy_with_pulp.id }
      assert_response :success
    end

    def test_lifecycle_environments_protected
      assert_protected_action(:lifecycle_environments, view_allowed_perms, denied_perms, [proxy_with_pulp.organizations.first], [proxy_with_pulp.locations.first]) do
        get :lifecycle_environments, params: { :id => proxy_with_pulp.id }
      end
    end

    def test_available_lifecycle_environments
      get :available_lifecycle_environments, params: { :id => proxy_with_pulp.id }
      assert_response :success
    end

    def test_available_lifecycle_environments_protected
      assert_protected_action(:available_lifecycle_environments, view_allowed_perms, denied_perms, [proxy_with_pulp.organizations.first], [proxy_with_pulp.locations.first]) do
        get :available_lifecycle_environments, params: { :id => proxy_with_pulp.id }
      end
    end

    def test_add_lifecycle_environment
      post :add_lifecycle_environment, params: { :id => proxy_with_pulp.id, :environment_id => environment.id }
      assert_response :success
    end

    def test_add_lifecycle_environment_protected
      assert_protected_action(:add_lifecycle_environment, [[:view_capsule_content, :manage_capsule_content, :view_lifecycle_environments]], denied_perms, [proxy_with_pulp.organizations.first], [proxy_with_pulp.locations.first]) do
        post :add_lifecycle_environment, params: { :id => proxy_with_pulp.id, :environment_id => environment.id }
      end
    end

    def test_remove_lifecycle_environment
      capsule_content.smart_proxy.add_lifecycle_environment(environment)

      delete :remove_lifecycle_environment, params: { :id => proxy_with_pulp.id, :environment_id => environment.id }
      assert_response :success
    end

    def test_remove_lifecycle_environment_protected
      assert_protected_action(:remove_lifecycle_environment, [[:view_capsule_content, :manage_capsule_content, :view_lifecycle_environments]], denied_perms, [proxy_with_pulp.organizations.first], [proxy_with_pulp.locations.first]) do
        delete :remove_lifecycle_environment, params: { :id => proxy_with_pulp.id, :environment_id => environment.id }
      end
    end

    def test_sync
      assert_async_task ::Actions::Katello::CapsuleContent::Sync do |capsule, options|
        assert_equal proxy_with_pulp.id, capsule.id
        assert_equal options[:environment_id], environment.id
      end

      post :sync, params: { :id => proxy_with_pulp.id, :environment_id => environment.id }
      assert_response :success
    end

    def test_sync_with_repo
      assert_async_task ::Actions::Katello::CapsuleContent::Sync do |capsule, options|
        assert_equal proxy_with_pulp.id, capsule.id
        assert_equal options[:repository_id], @repository.id
      end

      post :sync, params: { :id => proxy_with_pulp.id, :repository_id => @repository.id }
      assert_response :success
    end

    def test_sync_with_cv
      assert_async_task ::Actions::Katello::CapsuleContent::Sync do |capsule, options|
        assert_equal proxy_with_pulp.id, capsule.id
        assert_equal options[:content_view_id], @library_dev_view.id
      end

      post :sync, params: { :id => proxy_with_pulp.id, :content_view_id => @library_dev_view.id }
      assert_response :success
    end

    def test_sync_protected
      assert_protected_action(:sync, allowed_perms, denied_perms, [proxy_with_pulp.organizations.first], [proxy_with_pulp.locations.first]) do
        post :sync, params: { :id => proxy_with_pulp.id, :environment_id => environment.id }
      end
    end

    def test_sync_status
      get :sync_status, params: { :id => proxy_with_pulp.id }
      assert_response :success
    end

    def test_sync_status_protected
      assert_protected_action(:sync, view_allowed_perms, denied_perms, [proxy_with_pulp.organizations.first], [proxy_with_pulp.locations.first]) do
        get :sync_status, params: { :id => proxy_with_pulp.id }
      end
    end

    def test_cancel_sync
      get :cancel_sync, params: { :id => proxy_with_pulp.id }
      assert_response :success
    end

    def test_cancel_sync_protected
      assert_protected_action(:sync, allowed_perms, denied_perms, [proxy_with_pulp.organizations.first], [proxy_with_pulp.locations.first]) do
        get :cancel_sync, params: { :id => proxy_with_pulp.id }
      end
    end

    def test_update_counts
      assert_async_task ::Actions::Katello::CapsuleContent::UpdateContentCounts do |capsule|
        assert_equal proxy_with_pulp.id, capsule.id
      end

      post :update_counts, params: { :id => proxy_with_pulp.id }
      assert_response :success
    end

    [:counts, :sync_status].each do |action|
      test "#{action} aliases container counts without changing stored data" do
        counts = { 'docker_tag' => 4, 'docker_manifest' => 2, 'docker_manifest_list' => 0 }
        repo = { 'counts' => counts, 'metadata' => { 'content_type' => 'docker' } }
        repos = { '1' => repo, '2' => { 'counts' => { 'rpm' => 1 } } }
        stored = { 'content_view_versions' => { '3' => { 'repositories' => repos } } }
        original = stored.deep_dup
        SmartProxy.any_instance.stubs(:content_counts).returns(stored)
        get action, params: { id: proxy_with_pulp.id }
        assert_response :success
        body = JSON.parse(response.body)
        body = body.fetch('content_counts') if action == :sync_status
        result = body.dig('content_view_versions', '3', 'repositories')
        expected = counts.merge('container_tag' => 4, 'container_manifest' => 2, 'container_manifest_list' => 0)
        assert_equal expected, result['1']['counts']
        assert_equal repo['metadata'], result['1']['metadata']
        assert_equal repos['2'], result['2']
        assert_equal original, stored
      end
    end

    def test_counts
      SmartProxy.any_instance.expects(:content_counts).once
      get :counts, params: { :id => proxy_with_pulp.id }
      assert_response :success
    end

    def test_reclaim_space
      assert_async_task ::Actions::Pulp3::CapsuleContent::ReclaimSpace do |capsule|
        assert_equal proxy_with_pulp.id, capsule.id
      end

      post :reclaim_space, params: { :id => proxy_with_pulp.id }
      assert_response :success
    end
  end
end
