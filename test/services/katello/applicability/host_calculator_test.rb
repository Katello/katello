require 'katello_test_helper'

module Katello
  module Applicability
    class HostCalculatorTest < ActiveSupport::TestCase
      def stub_facet(error = nil)
        facet = mock('facet')
        expectation = facet.expects(:calculate_and_import_applicability)
        expectation.raises(error) if error
        ::Katello::Host::ContentFacet.stubs(:find_by_host_id).with(1).returns(facet)
      end

      def test_calculates_a_host
        stub_facet

        assert_equal :calculated, HostCalculator.calculate(1)
      end

      def test_skips_a_host_without_a_content_facet
        ::Katello::Host::ContentFacet.stubs(:find_by_host_id).with(1).returns(nil)
        Rails.logger.expects(:warn).with { |message| message.include?('non-existent') }

        assert_equal :calculated, HostCalculator.calculate(1)
      end

      def test_reports_errors_a_later_attempt_will_likely_avoid_as_transient
        [ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout, ActiveRecord::ConnectionNotEstablished].each do |error|
          stub_facet(error)
          Rails.logger.expects(:warn).with { |message| message.start_with?("Transient error calculating applicability for host 1: #{error}") }

          assert_equal :transient, HostCalculator.calculate(1)
        end
      end

      def test_reports_other_errors_as_failed
        [ActiveRecord::StatementInvalid, ActiveRecord::QueryCanceled].each do |error|
          stub_facet(error)
          Rails.logger.expects(:error).with { |message| message.start_with?("Error calculating applicability for host 1: #{error}") }

          assert_equal :failed, HostCalculator.calculate(1)
        end
      end

      def test_lets_an_interruption_through
        interruption = Class.new(Exception) # rubocop:disable Lint/InheritException
        stub_facet(interruption)

        assert_raises(interruption) { HostCalculator.calculate(1) }
      end
    end
  end
end
