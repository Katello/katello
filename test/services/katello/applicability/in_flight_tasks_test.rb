require 'katello_test_helper'

module Katello
  module Applicability
    class InFlightTasksTest < ActiveSupport::TestCase
      let(:bulk_generate) { ::Actions::Katello::Applicability::Hosts::BulkGenerate }

      def create_task(state: 'running', start_at: Time.zone.now, label: bulk_generate.name)
        FactoryBot.create(:dynflow_task, label: label, state: state, start_at: start_at, external_id: SecureRandom.uuid)
      end

      def test_counts_unfinished_tasks
        %w(pending planning planned running).each { |state| create_task(state: state) }

        assert_equal 4, InFlightTasks.count
      end

      def test_counts_tasks_scheduled_to_start_later
        create_task(state: 'scheduled', start_at: 1.minute.from_now)

        assert_equal 1, InFlightTasks.count
      end

      def test_finished_and_paused_tasks_are_not_in_flight
        create_task(state: 'stopped')
        create_task(state: 'paused')

        assert_equal 0, InFlightTasks.count
      end

      def test_other_tasks_are_not_counted
        create_task(label: ::Actions::Katello::Repository::Sync.name)

        assert_equal 0, InFlightTasks.count
      end
    end
  end
end
