require 'katello_test_helper'

module Katello
  class ContainerCountAliasesTest < ActiveSupport::TestCase
    test 'empty and unrelated capsule counts need no copies' do
      assert_nil ContainerCountAliases.for_capsule(nil)
      repos = { '1' => { 'counts' => {} }, '2' => { 'counts' => { 'rpm' => 5 } }, '3' => {} }
      versions = { '1' => {}, '2' => { 'repositories' => repos } }
      [{}, { 'content_view_versions' => {} }, { 'content_view_versions' => versions }].each do |data|
        assert_same data, ContainerCountAliases.for_capsule(data)
      end
    end

    test 'only changed branches are copied and the stored counts are preserved' do
      docker = { 'counts' => { 'docker_tag' => 0, 'docker_manifest' => 2 }, 'metadata' => { 'content_type' => 'docker' } }
      yum = { 'counts' => { 'rpm' => 5 } }
      versions = {
        '1' => { 'repositories' => { '10' => docker, '20' => yum } },
        '2' => { 'repositories' => { '30' => yum } },
      }
      data = { 'content_view_versions' => versions }
      original = data.deep_dup
      result = ContainerCountAliases.for_capsule(data).fetch('content_view_versions')
      repos = result['1']['repositories']

      assert_equal original, data
      assert_same versions['2'], result['2']
      assert_same yum, repos['20']
      assert_same docker['metadata'], repos['10']['metadata']
      assert_equal docker['counts'].merge('container_tag' => 0, 'container_manifest' => 2), repos['10']['counts']
    end
  end
end
