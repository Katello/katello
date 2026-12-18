module Katello
  module Applicability
    # BulkGenerate tasks draining the queue or about to. Paused tasks don't count: they aren't draining and have already
    # handed over to a successor. Listing the active states lets the query use the state index.
    class InFlightTasks
      ACTIVE_STATES = %w(pending scheduled planning planned running).freeze

      def self.count
        ForemanTasks::Task.where(label: ::Actions::Katello::Applicability::Hosts::BulkGenerate.name, state: ACTIVE_STATES).count
      end
    end
  end
end
