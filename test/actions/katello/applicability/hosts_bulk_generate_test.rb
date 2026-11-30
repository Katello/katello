require 'katello_test_helper'

module ::Actions::Katello::Applicability::Hosts
  class BulkGenerateTest < ActiveSupport::TestCase
    include Dynflow::Testing

    let(:action_class) { ::Actions::Katello::Applicability::Hosts::BulkGenerate }

    def run_bulk_generate(input = {})
      action = create_action(action_class)
      action.input.update(input)
      run_action action
    end

    it 'calculates applicability for its hosts' do
      host = hosts(:one)
      ::Katello::Host::ContentFacet.any_instance.expects(:calculate_and_import_applicability)

      action = run_bulk_generate(host_ids: [host.id])

      assert_equal "Bulk generate applicability for host #{host.name}", action.humanized_name
    end
  end
end
