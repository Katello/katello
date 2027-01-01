require 'katello_test_helper'

class ContainerContentRoutingTest < ActiveSupport::TestCase
  %w[tags manifests manifest_lists].each do |resource|
    test "container #{resource} routes match the Docker routes" do
      path = "/docker_#{resource}"
      [path, "#{path}/:id", "#{path}/compare", "#{path}/auto_complete_search",
       "/repositories/:repository_id#{path}", "/repositories/:repository_id#{path}/:id"].each do |endpoint|
        assert_container_alias(endpoint)
      end
    end
  end

  test 'tag autocomplete and repositories have container aliases' do
    assert_container_alias('/docker_tags/auto_complete_name')
    assert_container_alias('/docker_tags/:id/repositories')
  end

  test 'container manifest removal uses the existing removal action' do
    assert_container_alias('/repositories/:id/remove_docker_manifests', :put)
  end

  private

  def assert_container_alias(path, method = :get)
    current = path.sub('docker_', 'container_')
    legacy = recognize(path, method)
    assert_equal legacy, recognize(current, method)

    controller = "#{legacy[:controller].camelize}Controller".constantize
    apis = Apipie.get_method_description(controller, legacy[:action]).apis
    paths = apis.to_h { |api| [api.path.chomp('/'), api.options[:deprecated]] }
    assert paths.fetch(path), path
    refute paths.fetch(current), current
  end

  def recognize(path, method)
    url = path.sub(':repository_id', '2').sub(':id', '1')
    Katello::Engine.routes.recognize_path("/katello/api/v2#{url}", method: method)
  end
end
