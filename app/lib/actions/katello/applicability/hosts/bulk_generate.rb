module Actions
  module Katello
    module Applicability
      module Hosts
        # Claims and calculates batches of queued hosts until the queue is empty or TIME_LIMIT passes. Once stopped, it
        # releases the hosts it still holds, such as those that hit a transient error, and dispatches for any hosts left.
        class BulkGenerate < Actions::EntryAction
          # Keeps the output small when every host fails
          MAX_REPORTED_FAILURES = 100

          # Only set on tasks planned before upgrading. Remove with queue_planned_hosts, hostname and humanized_name's
          # single-host case once no such task can remain.
          input_format do
            param :host_ids, Array
          end

          # A task resumed after a pause runs again from a fresh start
          def run
            start

            # Tasks planned before upgrading restore the organization and location they were planned in, which hide
            # hosts in others
            ::Taxonomy.no_taxonomy_scope { drain }

            fail "Error calculating applicability for one or more hosts" if output[:failed_host_count] > 0
          end

          execution_plan_hooks.use :dispatch_successor, on: [:stopped, :paused]

          # A task with no output was cancelled, failed planning, or lost its worker mid-run, as output is only saved when
          # the run ends, so its hosts are released even then. Hosts it fails to release are taken again once their claim
          # expires. One that failed planning can run this hook inside the dispatch that planned it, which the delay keeps
          # from recursing.
          def dispatch_successor(_execution_plan)
            ::Katello::ApplicableHostQueue.release_hosts(execution_plan_id)
          ensure
            ran = output[:started_at].present?
            delay = ::Katello::Applicability::DrainPolicy::RETRY_DELAY if !ran || output[:drain_failed] || stalled?
            ::Katello::Applicability::Dispatcher.dispatch(delay: delay)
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

          def start
            output[:started_at] = Time.zone.now.to_i
            output[:host_count] = 0
            output[:failed_host_count] = 0
            output[:transient_host_count] = 0
            output[:failed_host_ids] = []
            output.delete(:drain_failed)
          end

          def started_at
            Time.zone.at(output[:started_at])
          end

          # Errors here fail the task as a whole: errors for single hosts are counted rather than raised.
          def drain
            queue_planned_hosts
            until (batch = ::Katello::ApplicableHostQueue.pop_hosts(execution_plan_id)).empty?
              calculate_batch(batch)
              break if Time.zone.now >= started_at + ::Katello::Applicability::DrainPolicy::TIME_LIMIT
            end
          rescue StandardError
            output[:drain_failed] = true
            raise
          end

          # Recorded once the push succeeds, so a task resumed after a failure queues its hosts again only if they weren't
          def queue_planned_hosts
            host_ids = Array(input[:host_ids])
            return if host_ids.empty? || output[:planned_hosts_queued]

            ::Katello::ApplicableHostQueue.push_hosts(host_ids)
            output[:planned_hosts_queued] = true
          end

          # Hosts are finished once per batch, so an interruption leaves the whole batch claimed until it's released
          def calculate_batch(batch)
            outcomes = batch.index_with { |host_id| ::Katello::Applicability::HostCalculator.calculate(host_id) }
            outcomes.each { |host_id, outcome| record(host_id, outcome) }
            ::Katello::ApplicableHostQueue.finish_hosts(execution_plan_id, outcomes.reject { |_, outcome| outcome == :transient }.keys)
          end

          # Every host the task took hit a transient error, so a successor would likely retry the same hosts and hit them
          # again
          def stalled?
            output[:transient_host_count] > 0 && output[:host_count] + output[:failed_host_count] == 0
          end

          def record(host_id, outcome)
            case outcome
            when :calculated
              output[:host_count] += 1
            when :transient
              output[:transient_host_count] += 1
            when :failed
              output[:failed_host_count] += 1
              output[:failed_host_ids] << host_id if output[:failed_host_ids].size < MAX_REPORTED_FAILURES
            end
          end
        end
      end
    end
  end
end
