module Actions
  module Katello
    module Applicability
      module Hosts
        # Pops and calculates batches of queued hosts until the queue is empty or the time limit passes
        class BulkGenerate < Actions::EntryAction
          # Errors from concurrent writers that a later attempt will likely avoid, including deadlocks
          TRANSIENT_ERRORS = [ActiveRecord::TransactionRollbackError, ActiveRecord::LockWaitTimeout].freeze
          # Spreads task overhead over many batches without holding a hosts queue worker for long
          TIME_LIMIT = 5.minutes
          # Keeps the output small when every host fails
          MAX_REPORTED_FAILURES = 100

          # Only set on tasks planned before upgrading
          input_format do
            param :host_ids, Array
          end

          def run
            deadline = TIME_LIMIT.from_now
            output[:host_count] = 0
            output[:failed_host_count] = 0
            output[:failed_host_ids] = []
            @requeue_host_ids = []

            @batch = (input[:host_ids] || ::Katello::ApplicableHostQueue.pop_hosts).dup
            until @batch.empty?
              calculate_batch
              break if Time.zone.now >= deadline
              @batch = ::Katello::ApplicableHostQueue.pop_hosts
            end

            fail "Error calculating applicability for one or more hosts" if output[:failed_host_count] > 0
          ensure
            # Requeued only now so this task doesn't keep retrying them. Includes the rest of the batch when the worker
            # stops mid-batch, since those hosts are no longer in the queue.
            requeue
          end

          def rescue_strategy
            Dynflow::Action::Rescue::Skip
          end

          def queue
            ::Katello::HOST_TASKS_QUEUE
          end

          def hostname(host_id)
            content_facet = ::Katello::Host::ContentFacet.find_by_host_id(host_id)
            content_facet&.host&.name
          end

          def humanized_name
            host_ids = input&.[](:host_ids)
            if host_ids&.length == 1
              _("Bulk generate applicability for host %s") % hostname(host_ids.first)
            else
              _("Bulk generate applicability for hosts")
            end
          end

          private

          def requeue
            transient = Array(@requeue_host_ids)
            unfinished = Array(@batch)
            return if transient.empty? && unfinished.empty?

            Rails.logger.warn("Requeueing hosts for applicability calculation: #{transient.size} after transient errors, " \
                              "#{unfinished.size} unfinished")
            ::Katello::Host::ContentFacet.trigger_applicability_generation(transient + unfinished)
          end

          # Each host leaves the batch only once handled, so an interruption leaves it to be requeued
          def calculate_batch
            while (host_id = @batch.first)
              calculate(host_id)
              @batch.shift
            end
          end

          def calculate(host_id)
            content_facet = ::Katello::Host::ContentFacet.find_by_host_id(host_id)
            if content_facet.present?
              content_facet.calculate_and_import_applicability
            else
              Rails.logger.warn(_("Content Facet for host with id %s is non-existent. Skipping applicability calculation.") % host_id)
            end
            output[:host_count] += 1
          rescue *TRANSIENT_ERRORS => e
            Rails.logger.warn("Requeueing host #{host_id} for applicability calculation after #{e.class}: #{e.message}")
            @requeue_host_ids << host_id
          rescue StandardError => e
            # Continue so one host's failure doesn't drop the rest of the batch
            Rails.logger.error("Error calculating applicability for host #{host_id}: #{e.class}: #{e.message}")
            output[:failed_host_count] += 1
            output[:failed_host_ids] << host_id if output[:failed_host_ids].size < MAX_REPORTED_FAILURES
          end
        end
      end
    end
  end
end
