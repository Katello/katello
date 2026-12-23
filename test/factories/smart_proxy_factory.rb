FactoryBot.modify do
  factory :smart_proxy do
    transient do
      download_policy { 'on_demand' }
      pulpcore { false }
    end

    # Foreman stubs every feature as running, which made each proxy a Pulp primary that is associated with every
    # organization and lifecycle environment on create
    before(:create, :build, :build_stubbed) do |_proxy, evaluator|
      next if evaluator.pulpcore
      features = (Feature.name_map.keys - [::SmartProxy::PULP3_FEATURE.downcase]).index_with { { 'state' => 'running' } }
      features['dhcp']&.merge!('capabilities' => ['dhcp_filename_hostname', 'dhcp_filename_ipv4'])
      ProxyAPI::V2::Features.any_instance.stubs(:features).returns(features)
    end

    trait :with_pulp3 do
      pulpcore { true }

      after(:create) do |proxy, _evaluator|
        plugins = Katello::RepositoryTypeManager.enabled_repository_types.values.map(&:pulp3_plugin).compact
        v3_feature = Feature.find_or_create_by(:name => ::SmartProxy::PULP3_FEATURE)
        proxy.features << v3_feature unless proxy.features.include?(v3_feature)

        smart_proxy_feature = proxy.smart_proxy_features.find { |spf| spf.feature_id == v3_feature.id }
        smart_proxy_feature.capabilities = plugins
        smart_proxy_feature.settings ||= {}
        smart_proxy_feature.settings[:pulp_url] = "https://#{Socket.gethostname}"
        smart_proxy_feature.settings[:content_app_url] = "http://localhost:24816"
        smart_proxy_feature.save!
      end
    end

    trait :pulp_mirror do
      pulpcore { true }

      after(:create) do |proxy, _evaluator|
        proxy.locations = proxy.organizations = proxy.lifecycle_environments = []

        v3_feature = Feature.find_or_create_by(:name => ::SmartProxy::PULP3_FEATURE)
        proxy.features << v3_feature unless proxy.features.include?(v3_feature)
        smart_proxy_feature = proxy.smart_proxy_features.find { |spf| spf.feature_id == v3_feature.id }
        smart_proxy_feature.settings ||= {}
        smart_proxy_feature.settings[:mirror] = true
        smart_proxy_feature.save!
      end
    end
  end
end
