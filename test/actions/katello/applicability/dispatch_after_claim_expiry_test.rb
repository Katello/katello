require 'katello_test_helper'

module ::Actions::Katello::Applicability::Hosts
  class DispatchAfterClaimExpiryTest < ActiveSupport::TestCase
    include Dynflow::Testing

    it 'dispatches' do
      ::Katello::Applicability::Dispatcher.expects(:dispatch)

      run_action create_action(DispatchAfterClaimExpiry)
    end
  end
end
