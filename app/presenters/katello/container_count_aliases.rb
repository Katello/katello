module Katello
  module ContainerCountAliases
    CONTENT_ALIASES = {
      'docker_manifest' => 'container_manifest',
      'docker_manifest_list' => 'container_manifest_list',
      'docker_tag' => 'container_tag',
    }.freeze
    VERSION_ALIASES = CONTENT_ALIASES.to_h { |key, name| ["#{key}_count", "#{name}_count"] }
                                     .merge("docker_repository_count" => "container_repository_count").freeze

    def self.for_repository(counts)
      with_aliases(counts.stringify_keys, CONTENT_ALIASES)
    end

    def self.for_version(counts)
      with_aliases(counts, VERSION_ALIASES)
    end

    def self.for_capsule(content_counts)
      versions = content_counts&.[]('content_view_versions')
      return content_counts unless versions

      # Copy only the path to changed counts. Metadata and unrelated repositories
      # can be shared with the stored Smart Proxy data because we never edit them.
      updated_versions = nil
      versions.each do |id, version|
        repositories = repositories_with_aliases(version['repositories'])
        next unless repositories

        updated_versions ||= versions.dup
        updated_versions[id] = version.merge('repositories' => repositories)
      end
      updated_versions ? content_counts.merge('content_view_versions' => updated_versions) : content_counts
    end

    def self.repositories_with_aliases(repositories)
      updated = nil
      repositories&.each do |id, repo|
        counts = repo['counts']
        next unless counts

        aliased = with_aliases(counts, CONTENT_ALIASES)
        next if aliased.equal?(counts)

        updated ||= repositories.dup
        updated[id] = repo.merge('counts' => aliased)
      end
      updated
    end

    def self.with_aliases(counts, aliases)
      result = nil
      aliases.each do |key, name|
        next unless counts.key?(key)

        result ||= counts.dup
        result[name] = counts[key]
      end
      result || counts
    end
    private_class_method :with_aliases, :repositories_with_aliases
  end
end
