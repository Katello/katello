module Actions
  module Katello
    module Repository
      class DownloadBootFiles < Actions::Base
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
          tftp_proxies = ::SmartProxy.unscoped.with_features('TFTP').select do |proxy|
            proxy.hostname == content_source.hostname
          end
          return if tftp_proxies.empty?

          ::User.as_anonymous_admin do
            os = ::Redhat.find_or_create_operating_system(repository)
            download_boot_files(repository, content_source, tftp_proxies, os)
          end
        end

        def humanized_name
          _("Download repository boot files")
        end

        def rescue_strategy_for_self
          Dynflow::Action::Rescue::Skip
        end

        private

        def download_boot_files(repository, content_source, tftp_proxies, os)
          source = ::Katello::KickstartBootFileSource.new(repository, content_source, os)
          return unless os.bootloader_universe_boot_files(source.architectures.first)

          downloader = ::Foreman::BootloaderUniverse::Download
          tftp_proxy = tftp_proxies.find { |proxy| downloader.universe_capable?(proxy, os) }
          return unless tftp_proxy

          result = downloader.new(operatingsystem: os, source: source, smart_proxy_ids: [tftp_proxy.id]).call
          output[:boot_file_download] = result
          failed = result[:results].find { |entry| !entry[:accepted] }
          fail failed[:error] if failed
        end
      end
    end
  end
end
