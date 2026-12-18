module Actions
  module Katello
    module Applicability
      module Hosts
        # Scheduled for when the claims a BulkGenerate task failed to release expire. Unlike a scheduled BulkGenerate, it
        # isn't counted as in flight while it waits.
        class DispatchAfterClaimExpiry < Actions::EntryAction
          def run
            ::Katello::Applicability::Dispatcher.dispatch
          end

          def humanized_name
            _("Dispatch applicability tasks for hosts whose claim expired")
          end
        end
      end
    end
  end
end
