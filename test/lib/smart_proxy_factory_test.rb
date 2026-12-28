require 'katello_test_helper'

module Katello
  # Creating a Pulp primary is slow, so a plain smart proxy must not become one.
  # Don't stub associate_features here: it is what adds the features.
  class SmartProxyFactoryTest < ActiveSupport::TestCase
    def test_plain_smart_proxy_is_not_a_pulp_primary
      proxy = FactoryBot.create(:smart_proxy)

      assert_not_empty proxy.features
      refute proxy.pulp_primary?
      assert_empty proxy.lifecycle_environments
    end

    def test_with_pulp3_is_a_pulp_primary
      assert FactoryBot.create(:smart_proxy, :with_pulp3).pulp_primary?
    end
  end
end
