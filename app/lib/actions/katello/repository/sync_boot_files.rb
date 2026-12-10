module Actions
  module Katello
    module Repository
      class SyncBootFiles < Actions::Base
        input_format do
          param :id, Integer
          param :capsule_id, Integer
        end

        def run
          return unless defined?(::Foreman::BootloaderUniverse::Download)

          repository = ::Katello::Repository.find(input[:id])
          return unless repository.redhat? && repository.distribution_bootable?
          # Smart Proxy fetches the archive without a Pulp client certificate.
          return unless repository.unprotected

          content_source = input[:capsule_id] ? ::SmartProxy.unscoped.find(input[:capsule_id]) : ::SmartProxy.pulp_primary!
          tftp_proxy = content_source.self_or_colocated_with_feature('TFTP')
          return unless tftp_proxy

          ::User.as_anonymous_admin do
            os = ::Redhat.find_or_create_operating_system(repository)
            sync_boot_files(repository, content_source, tftp_proxy, os)
          end
        end

        def humanized_name
          _("Sync repository boot files")
        end

        def rescue_strategy_for_self
          Dynflow::Action::Rescue::Skip
        end

        private

        def sync_boot_files(repository, content_source, tftp_proxy, os)
          source = ::Katello::KickstartBootFileSource.new(repository, content_source, os)
          return unless os.bootloader_universe_boot_files(source.architectures.first)

          downloader = ::Foreman::BootloaderUniverse::Download
          return unless downloader.universe_capable?(tftp_proxy, os)

          result = downloader.new(operatingsystem: os, source: source, smart_proxy_ids: [tftp_proxy.id]).call
          output[:boot_file_sync] = result
          failed = result[:results].find { |entry| !entry[:accepted] }
          fail failed[:error] if failed
        end
      end
    end
  end
end
