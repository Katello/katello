require 'katello_test_helper'

module Katello
  module Pulp3
    class SmartProxyRepositoryCurrentRepositoriesTest < ActiveSupport::TestCase
      def setup
        @smart_proxy = smart_proxies(:four)
        @service = Katello::Pulp3::SmartProxyRepository.new(@smart_proxy)
        @repo = katello_repositories(:fedora_17_x86_64)
        @api = mock('api')
        @repo_type = stub(:id => @repo.content_type.to_sym, :pulp3_api => @api)
        @service.stubs(:pulp3_enabled_repo_types).returns([@repo_type])
        @smart_proxy.stubs(:pulp3_support?).returns(true)
      end

      def test_scopes_the_pulp_lookup_to_the_given_repositories
        @api.expects(:list_all).with(:name_in => [@repo.pulp_id]).returns([])

        assert_empty @service.current_repositories(nil, nil, :repository_ids => [@repo.id])
      end

      def test_returns_repositories_present_on_the_capsule
        @api.stubs(:list_all).returns([OpenStruct.new(:name => @repo.pulp_id)])

        assert_equal [@repo], @service.current_repositories(nil, nil, :repository_ids => [@repo.id])
      end

      def test_does_not_query_pulp_without_selected_repositories
        @api.expects(:list_all).never

        assert_empty @service.current_repositories(nil, nil, :repository_ids => [])
      end

      def test_queries_each_repository_type_only_for_its_own_repositories
        docker_repo = katello_repositories(:pulp3_docker_1)
        yum_api = mock('yum_api')
        docker_api = mock('docker_api')
        yum_type = stub(:id => :yum, :pulp3_api => yum_api)
        docker_type = stub(:id => :docker, :pulp3_api => docker_api)
        @service.stubs(:pulp3_enabled_repo_types).returns([yum_type, docker_type])

        yum_api.expects(:list_all).with(:name_in => [@repo.pulp_id]).returns([])
        docker_api.expects(:list_all).with(:name_in => [docker_repo.pulp_id]).returns([])

        assert_empty @service.current_repositories(nil, nil,
                                                   :repository_ids => [@repo.id, docker_repo.id])
      end
    end
  end
end
