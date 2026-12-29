module Katello
  module Applicability
    # Calculates one host's applicability and returns the outcome rather than raising, so callers can carry on with other
    # hosts: :calculated, :transient for an error a later attempt will likely avoid, or :failed
    class HostCalculator
      # Errors from concurrent writers, such as deadlocks and lock wait timeouts, or from losing the database connection
      TRANSIENT_ERRORS = [ActiveRecord::TransactionRollbackError, ActiveRecord::LockWaitTimeout,
                          ActiveRecord::ConnectionNotEstablished].freeze

      def self.calculate(host_id)
        content_facet = ::Katello::Host::ContentFacet.find_by_host_id(host_id)
        if content_facet.present?
          content_facet.calculate_and_import_applicability
        else
          Rails.logger.warn(_("Content Facet for host with id %s is non-existent. Skipping applicability calculation.") % host_id)
        end
        :calculated
      rescue *TRANSIENT_ERRORS => e
        Rails.logger.warn("Transient error calculating applicability for host #{host_id}: #{e.class}: #{e.message}")
        :transient
      rescue StandardError => e
        Rails.logger.error("Error calculating applicability for host #{host_id}: #{e.class}: #{e.message}")
        :failed
      end
    end
  end
end
