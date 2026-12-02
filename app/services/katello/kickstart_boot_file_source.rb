require 'ostruct'

module Katello
  class KickstartBootFileSource
    attr_reader :architectures

    def initialize(repository, content_source, operatingsystem)
      @operatingsystem = operatingsystem
      @architectures = [::Architecture.new(name: repository.distribution_arch)]
      @provider = ManagedContentMediumProvider.new(OpenStruct.new(
        kickstart_repository: repository, content_source: content_source
      ))
    end

    def prefix_for(architecture)
      @provider.boot_file_source_uri(operatingsystem: @operatingsystem, architecture: architecture).to_s
    end

    def legacy_provider_for(_architecture)
      @provider
    end
  end
end
