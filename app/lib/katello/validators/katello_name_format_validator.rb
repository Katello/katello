# encoding: utf-8

module Katello
  module Validators
    class KatelloNameFormatValidator < ActiveModel::EachValidator
      def validate_each(record, attribute, value)
        if value.present?
          NoTrailingSpaceValidator.validate_trailing_space(record, attribute, value)
          KatelloNameFormatValidator.validate_length(record, attribute, value)
        elsif !presence_validated?(record, attribute)
          record.errors.add(attribute, N_("cannot be blank"))
        end
      end

      # Models that already validate presence report "can't be blank".
      # Skip a second blank-name message from this validator.
      private def presence_validated?(record, attribute)
        return false unless record.class.respond_to?(:validators_on)

        record.class.validators_on(attribute).any? do |validator|
          validator.is_a?(ActiveModel::Validations::PresenceValidator)
        end
      end

      def self.validate_length(record, attribute, value, min_length = 1)
        if value && !(value.length >= min_length)
          record.errors.add(attribute, _("must contain at least %s character") % min_length)
        end
      end
    end
  end
end
