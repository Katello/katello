require 'katello_test_helper'

module Katello
  module Service
    class RegistrationManagerTestBase < ActiveSupport::TestCase
      include VCR::TestCase
    end

    # rubocop:disable Metrics/ClassLength
    class RegistrationManager < RegistrationManagerTestBase
      include FactImporterIsolation
      allow_transactions_for_any_importer

      before :all do
        set_user
        @content_view = katello_content_views(:library_dev_view)
        @library = katello_environments(:library)
        @content_view_environment = katello_content_view_environments(:library_dev_view_library)
        @activation_key = katello_activation_keys(:library_dev_staging_view_key)
        @host_collection = katello_host_collections(:simple_host_collection)
        @one_host_limit_host_collection = katello_host_collections(:one_host_limit_host_collection)
        @activation_key.host_collections << @host_collection
        @org = @library.organization
        @facts = {'network.hostname' => 'foo.example.com'}
        @host = FactoryBot.create(:host, organization: @org)
      end

      after :all do
        @activation_key.host_collections.delete_all
      end

      after do
        Setting[:retain_build_profile_upon_unregistration] = false
      end

      let(:rhsm_params) { {:name => 'foobar.example.com', :facts => @facts, :type => 'system'} }

      class ValidateHostsTest < ActiveSupport::TestCase
        def setup
          @org = get_organization
          @klass = Katello::RegistrationManager
          @host = FactoryBot.create(:host, :with_subscription, organization: @org)
        end

        def test_different_org
          org2 = taxonomies(:organization2)

          error = assert_raises(Katello::Errors::RegistrationError) { @klass.existing_host_for_registration(@host.name, nil, org2, host_uuid_overridden: nil) }

          assert_match(/different org/, error.message)
        end

        def test_multiple_hosts
          dmi_uuid = 'shared_system_uuid'
          @host.subscription_facet.update(dmi_uuid: dmi_uuid)
          other = FactoryBot.create(:host, :with_subscription, organization: @org)
          other.subscription_facet.update(dmi_uuid: dmi_uuid)

          error = assert_raises(Katello::Errors::RegistrationError) { @klass.existing_host_for_registration(@host.name, dmi_uuid, @org, host_uuid_overridden: nil) }
          assert_match(/matches other registered/, error.message)
        end

        def test_new_host_existing_uuid
          existing_uuid = 'existing_system_uuid'
          @host.subscription_facet.update(dmi_uuid: existing_uuid)

          error = assert_raises(Katello::Errors::RegistrationError) { @klass.existing_host_for_registration('new_host_name', existing_uuid, @org, host_uuid_overridden: existing_uuid) }
          assert_match(/matches other registered/, error.message)
        end

        def test_existing_host_mismatch_uuid
          @host.subscription_facet.update(dmi_uuid: 'existing_system_uuid')
          Setting[:host_profile_assume] = false

          error = assert_raises(Katello::Errors::RegistrationError) { @klass.existing_host_for_registration(@host.name, 'different-uuid', @org, host_uuid_overridden: false) }
          assert_match(/DMI UUID that differs/, error.message)

          # if a registering client is matched by hostname to an existing profile
          # but its UUID has changed *and* is still unique, allow the registration when enabled
          Setting[:host_profile_assume] = true

          assert @klass.existing_host_for_registration(@host.name, 'different-uuid', @org)
        end

        def test_host_profile_assume_build_mode_only_not_in_build
          @host.subscription_facet.update(dmi_uuid: 'existing_system_uuid')
          Setting[:host_profile_assume] = false
          Setting[:host_profile_assume_build_can_change] = true
          refute @host.build
          error = assert_raises(Katello::Errors::RegistrationError) { @klass.existing_host_for_registration(@host.name, 'different-uuid', @org, host_uuid_overridden: false) }
          assert_match(/DMI UUID that differs/, error.message)
        end

        def test_host_profile_assume_build_mode_only_in_build
          Setting[:host_profile_assume] = false
          Setting[:host_profile_assume_build_can_change] = true
          @host = FactoryBot.create(:host, :with_subscription, :managed, organization: @org, build: true)
          @host.subscription_facet.update(dmi_uuid: 'existing_system_uuid')
          # if a registering client is matched by hostname to an existing profile
          # but its UUID has changed *and* is still unique, also it is in build mode
          # then allow the registration when enabled
          assert @klass.existing_host_for_registration(@host.name, 'different-uuid', @org, host_uuid_overridden: true)
        end

        def test_re_register_build_mode
          @host = FactoryBot.create(:host, :with_subscription, :managed, organization: @org)
          @host.subscription_facet.update(dmi_uuid: 'existing_system_uuid')
          refute @host.build
          Setting[:host_re_register_build_only] = true

          error = assert_raises(Katello::Errors::RegistrationError) { @klass.existing_host_for_registration(@host.name, @host.uuid, @org, host_uuid_overridden: nil) }
          assert_match(/currently registered/, error.message)

          @host.update(build: true)
          assert @klass.existing_host_for_registration(@host.name, 'existing_system_uuid', @org, host_uuid_overridden: true)
        end

        def test_resolves_the_host_in_the_registering_organization
          dmi_uuid = 'shared_across_orgs'
          org2 = taxonomies(:organization2)
          foreign = FactoryBot.create(:host, :with_subscription, organization: org2)
          foreign.subscription_facet.update(dmi_uuid: dmi_uuid)
          local = FactoryBot.create(:host, :with_subscription, organization: @org)
          local.subscription_facet.update(dmi_uuid: dmi_uuid)

          # both match the dmi_uuid, only one matches the name and the organization
          assert_equal local, @klass.existing_host_for_registration(local.name, dmi_uuid, @org, host_uuid_overridden: true)
        end

        def test_existing_uuid_and_name
          @host.subscription_facet.update(dmi_uuid: 'host3-uuid')

          assert @klass.existing_host_for_registration(@host.name, 'host3-uuid', @org)
        end

        def test_build_matching_hostname_new_uuid
          @host = FactoryBot.create(:host, :with_subscription, :managed, organization: @org, build: true)
          @host.subscription_facet.update(dmi_uuid: SecureRandom.uuid)

          assert @klass.existing_host_for_registration(@host.name, 'different-uuid', @org, host_uuid_overridden: true)
        end

        def test_existing_host_null_uuid
          # this test case is critical for bootstrap.py which creates a host via API (which lacks the dmi uuid fact)
          # and *then* registers to it with subscription-manager
          assert_empty @host.fact_values

          assert @klass.existing_host_for_registration(@host.name, 'different-uuid', @org, host_uuid_overridden: true)
        end
      end

      def test_determine_host_dmi_uuid_unique
        result = Katello::RegistrationManager.determine_host_dmi_uuid(facts: {'dmi.system.uuid' => 'unique-dmi-uuid'})

        assert_equal ['unique-dmi-uuid', false], result
      end

      def test_determine_host_dmi_uuid_duplicate
        Setting[:host_dmi_uuid_duplicates] = ['duplicate-dmi-uuid']

        SecureRandom.stubs(:uuid).returns('generated-uuid')

        result = Katello::RegistrationManager.determine_host_dmi_uuid(facts: {'dmi.system.uuid' => 'duplicate-dmi-uuid'})

        assert_equal ['generated-uuid', true], result
      end

      def test_find_existing_hosts
        fact_host = FactoryBot.create(:host, :with_subscription)

        # matching dmi.system.uuid OR hostname
        fact_host.subscription_facet.update(dmi_uuid: 'some-uuid')
        result = Katello::RegistrationManager.find_existing_hosts(@host.name, 'some-uuid')

        assert_equal [@host, fact_host].sort, result.sort

        # nil & allowed duplicate uuids
        [nil] + Katello::Host::SubscriptionFacet::DMI_UUID_ALLOWED_DUPS.each do |dup|
          fact_host.subscription_facet.update(dmi_uuid: dup)
          result = Katello::RegistrationManager.find_existing_hosts('inexistent_host', dup)
          assert_empty result
        end
      end

      def test_process_registration_activation_keys
        Location.expects(:default_host_subscribe_location!).returns(nil)
        host = mock(organization: @org)
        ::Katello::RegistrationManager.expects(:new_host_from_facts).with(rhsm_params[:facts], @org, nil).returns(host)
        ::Katello::RegistrationManager.expects(:register_host).with(host, rhsm_params, nil, [@activation_key])

        ::Katello::RegistrationManager.process_registration(rhsm_params, nil, [@activation_key])
      end

      def test_process_registration_new_host
        Location.expects(:default_host_subscribe_location!).returns(nil)
        host = mock(organization: @org)
        ::Katello::RegistrationManager.expects(:new_host_from_facts).with(rhsm_params[:facts], @org, nil).returns(host)
        ::Katello::RegistrationManager.expects(:register_host).with(host, rhsm_params, [@content_view_environment], [])

        ::Katello::RegistrationManager.process_registration(rhsm_params, [@content_view_environment])
      end

      def test_process_registration_existing_host
        host = FactoryBot.create(:host, :with_content, :organization_id => @org.id)
        @facts = {'network.hostname' => host.name}
        ::Host::Managed.any_instance.stubs(:refresh_statuses)

        ::Katello::RegistrationManager.expects(:register_host).with(host, rhsm_params, [@content_view_environment], [])

        ::Katello::RegistrationManager.process_registration(rhsm_params, [@content_view_environment])
      end

      def test_process_registration_uuid_override
        host = FactoryBot.create(:host, :with_subscription, :organization_id => @org.id)
        @facts = {'network.hostname' => host.name, 'dmi.system.uuid' => 'duplicate-dmi-uuid'}

        Setting[:host_dmi_uuid_duplicates] = ['duplicate-dmi-uuid']

        ::Katello::RegistrationManager.expects(:register_host).with(host, rhsm_params, [@content_view_environment], [])

        ::Katello::RegistrationManager.process_registration(rhsm_params, [@content_view_environment])

        assert host.subscription_facet.dmi_uuid_override
      end

      def test_registration
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @library.organization)

        ::Katello::RegistrationManager.expects(:get_uuid).returns("fake-uuid-from-katello")

        ::Katello::Resources::Candlepin::Consumer.expects(:create).with([@content_view_environment.cp_id], rhsm_params, [], @library.organization).returns('uuid' => 'fake-uuid-from-candlepin')
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_hypervisor).twice
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_guests).twice

        ::Host::Managed.any_instance.stubs(:refresh_statuses)
        ::Katello::RegistrationManager.register_host(new_host, rhsm_params, [@content_view_environment])

        assert_equal new_host.subscription_facet.uuid, 'fake-uuid-from-candlepin'
      end

      def test_registration_forwards_cryptographic_capabilities
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @library.organization)
        # RSA + ML-DSA-65 key OIDs; SHA256withRSA + ML-DSA-65 signature OIDs
        crypto_capabilities = {
          'keyAlgorithms' => ['1.2.840.113549.1.1.1', '2.16.840.1.101.3.4.3.18'],
          'signatureAlgorithms' => ['1.2.840.113549.1.1.11', '2.16.840.1.101.3.4.3.18'],
        }
        params = rhsm_params.merge(:cryptographicCapabilities => crypto_capabilities)

        ::Katello::RegistrationManager.expects(:get_uuid).returns("fake-uuid-from-katello")

        ::Katello::Resources::Candlepin::Consumer.expects(:create).with([@content_view_environment.cp_id], params, [], @library.organization).returns('uuid' => 'fake-uuid-from-candlepin')
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_hypervisor).twice
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_guests).twice

        ::Host::Managed.any_instance.stubs(:refresh_statuses)
        ::Katello::RegistrationManager.register_host(new_host, params, [@content_view_environment])

        assert_equal new_host.subscription_facet.uuid, 'fake-uuid-from-candlepin'
      end

      def test_registration_activation_key
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @host_collection.organization)
        cvpe = Katello::ContentViewEnvironment.where(:content_view_id => @activation_key.single_content_view, :environment_id => @activation_key.single_lifecycle_environment).first

        ::Katello::RegistrationManager.expects(:get_uuid).returns("fake-uuid-from-katello")

        ::Katello::Resources::Candlepin::Consumer.expects(:create).with([cvpe.cp_id], rhsm_params, ["cp_name_baz"], @host_collection.organization).returns('uuid' => 'fake-uuid-from-katello')
        Katello::ActivationKey.any_instance.stubs(:cp_name).returns('cp_name_baz')
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_hypervisor).twice
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_guests).twice
        ::Host::Managed.any_instance.stubs(:refresh_statuses)

        ::Katello::RegistrationManager.register_host(new_host, rhsm_params, [cvpe], [@activation_key])

        new_host_cvenv = new_host.content_facet.content_view_environments.first
        assert_equal @activation_key.single_lifecycle_environment, new_host_cvenv.lifecycle_environment
        assert_equal @activation_key.single_content_view, new_host_cvenv.content_view

        assert_includes new_host.host_collections, @host_collection
      end

      def test_registration_sets_priorities_for_new_content_facet_with_multiple_cvenvs
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @library.organization)
        cvenvs = [
          katello_content_view_environments(:library_dev_view_dev),
          katello_content_view_environments(:library_dev_staging_view_dev),
        ]

        ::Katello::RegistrationManager.expects(:get_uuid).returns("fake-uuid-from-katello")
        ::Katello::Resources::Candlepin::Consumer.expects(:create).with(cvenvs.map(&:cp_id), rhsm_params, [], @library.organization).returns('uuid' => 'fake-uuid-from-candlepin')
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_hypervisor).twice
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_guests).twice
        ::Host::Managed.any_instance.stubs(:refresh_statuses)

        ::Katello::RegistrationManager.register_host(new_host, rhsm_params, cvenvs)

        priorities = new_host.content_facet.content_view_environment_content_facets.
          reorder(:priority).
          pluck(:content_view_environment_id, :priority)
        assert_equal [[cvenvs[0].id, 0], [cvenvs[1].id, 1]], priorities
      end

      def test_registration_with_host_collection_max_hosts_exceeded
        @activation_key.host_collections << @one_host_limit_host_collection
        existing_host = ::Host::Managed.create(:name => 'alreadyhere.example.com', :managed => false, :organization => @one_host_limit_host_collection.organization)
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @one_host_limit_host_collection.organization)
        cvpe = Katello::ContentViewEnvironment.where(:content_view_id => @activation_key.single_content_view, :environment_id => @activation_key.single_lifecycle_environment).first
        @one_host_limit_host_collection.hosts << existing_host
        assert_equal 1, @one_host_limit_host_collection.hosts.count
        assert_equal 1, @one_host_limit_host_collection.max_hosts

        assert_raises(RuntimeError, "Host collection 'Single-host Collection' exceeds maximum usage limit of '1'") do
          ::Katello::RegistrationManager.register_host(new_host, rhsm_params, [cvpe], [@activation_key])
        end

        refute_includes new_host.host_collections, @host_collection
      end

      def test_re_registering_host_already_in_full_host_collection # rubocop:disable Metrics/AbcSize
        ::Host::Managed.any_instance.stubs(:update_candlepin_associations)
        @activation_key.host_collections << @one_host_limit_host_collection
        existing_host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                          :lifecycle_environment => @library, :organization => @content_view.organization)
        @one_host_limit_host_collection.hosts << existing_host
        assert_equal 1, @one_host_limit_host_collection.hosts.count
        assert_equal 1, @one_host_limit_host_collection.max_hosts

        ::Katello::RegistrationManager.expects(:get_uuid).returns("fake-uuid-from-katello")
        ::Katello::Resources::Candlepin::Consumer.expects(:destroy)
        ::Katello::Resources::Candlepin::Consumer.expects(:create)
          .with([@content_view_environment.cp_id], rhsm_params, ["cp_name_baz"], @content_view.organization)
          .returns('uuid' => 'fake-uuid-from-katello')
        Katello::ActivationKey.any_instance.stubs(:cp_name).returns('cp_name_baz')
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_hypervisor).twice
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_guests).twice
        ::Host::Managed.any_instance.stubs(:refresh_statuses)

        ::Katello::RegistrationManager.register_host(existing_host, rhsm_params, [@content_view_environment], [@activation_key])

        assert_equal 'fake-uuid-from-katello', existing_host.subscription_facet.uuid
        assert_includes existing_host.host_collections, @one_host_limit_host_collection
      end

      def test_lookup_content_view_environments_raises_without_cvenvs
        empty_key = katello_activation_keys(:simple_key)
        empty_key.stubs(:content_view_environments).returns([])
        assert_raises(RuntimeError) do
          ::Katello::RegistrationManager.send(:lookup_content_view_environments, [empty_key])
        end
      end

      def test_registration_existing_host
        # Only called once from before_update callback, not from setter (SAT-36519 fix)
        ::Host::Managed.any_instance.expects(:update_candlepin_associations).times(1)
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                   :lifecycle_environment => @library, :organization => @content_view.organization)
        ::Katello::Resources::Candlepin::Consumer.expects(:destroy)
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_hypervisor).twice
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_guests).twice
        ::Katello::RegistrationManager.expects(:get_uuid).returns("fake-uuid-from-katello")
        ::Host::Managed.any_instance.stubs(:refresh_statuses)

        ::Katello::Resources::Candlepin::Consumer.expects(:create).with([@content_view_environment.cp_id], rhsm_params, [], @content_view.organization).returns('uuid' => 'fake-uuid-from-katello')

        ::Katello::RegistrationManager.register_host(@host, rhsm_params, [@content_view_environment])
      end

      def test_force_registration_existing_host
        # When unregister_host raises RestClient::Gone, the consumer is already gone from Candlepin
        # so update_candlepin_associations should NOT be called (there's nothing to update)
        ::Host::Managed.any_instance.expects(:update_candlepin_associations).never
        ::Katello::RegistrationManager.expects(:unregister_host).raises(HttpResource::HttpError.new(message: 'Gone', code: '410', service_code: ''))
        ::Katello::RegistrationManager.expects(:create_in_candlepin)
        ::Katello::RegistrationManager.expects(:finalize_registration)
        Rails.logger.expects(:debug).with("Host #{@host.name} has been removed in preparation for reregistration")
        Rails.logger.expects(:debug).with("ContentFacet: Marking content view environments changed for host #{@host.name}").times(1)
        ::Katello::RegistrationManager.register_host(@host, rhsm_params, [@content_view_environment])
      end

      def test_unregister_host
        ::Host::Managed.any_instance.stubs(:update_candlepin_associations)
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                   :lifecycle_environment => @library, :organization => @content_view.organization)
        ::Host::Managed.any_instance.stubs(:refresh_statuses)
        ::Katello::Resources::Candlepin::Consumer.expects(:destroy)
        ::Katello::Applicability::Dispatcher.expects(:dispatch).never
        ::Katello::RegistrationManager.unregister_host(@host, :unregistering => true)
      end

      def test_destroy_host
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                   :lifecycle_environment => @library, :organization => @content_view.organization)

        ::Host.expects(:find).returns(@host)
        ::Katello::Resources::Candlepin::Consumer.expects(:destroy)

        @host.expects(:destroy).returns(true)

        ::Katello::RegistrationManager.unregister_host(@host)
      end

      def test_unregister_host_rhsm_facts
        FactValue.create!(value: 'something', host: @host, fact_name: RhsmFactName.create(name: 'some-fact'))

        ::Katello::RegistrationManager.unregister_host(@host, unregistering: true)

        assert_empty @host.rhsm_fact_values
      end

      def test_unregister_host_resets_content_source
        ::Host::Managed.any_instance.stubs(:update_candlepin_associations)
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                    :lifecycle_environment => @library, :organization => @content_view.organization)
        pulp3_proxy = FactoryBot.create(:smart_proxy, :with_pulp3)
        @host.content_facet.update(:content_source_id => pulp3_proxy.id)
        ::Katello::Resources::Candlepin::Consumer.expects(:destroy)

        ::Katello::RegistrationManager.unregister_host(@host, unregistering: true)

        refute_nil @host.content_facet.content_source
        assert_equal ::SmartProxy.pulp_primary, @host.content_facet.content_source
      end

      def test_unregister_host_clears_build_profile_when_setting_disabled
        ::Host::Managed.any_instance.stubs(:update_candlepin_associations)
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                    :lifecycle_environment => @library, :organization => @content_view.organization)
        kickstart_repo = katello_repositories(:fedora_17_x86_64)
        pulp3_proxy = FactoryBot.create(:smart_proxy, :with_pulp3)
        @host.content_facet.update(:kickstart_repository_id => kickstart_repo.id, :content_source_id => pulp3_proxy.id)
        Setting[:retain_build_profile_upon_unregistration] = false
        refute Setting[:retain_build_profile_upon_unregistration]
        ::Katello::Resources::Candlepin::Consumer.expects(:destroy)

        ::Katello::RegistrationManager.unregister_host(@host, unregistering: true)

        # Verify provisioning information is cleared
        assert_empty @host.content_facet.content_view_environments
        assert_nil @host.content_facet.kickstart_repository_id
        assert_equal ::SmartProxy.pulp_primary, @host.content_facet.content_source
        # Verify other data is still cleared as expected
        assert_empty @host.content_facet.bound_repositories
        assert_empty @host.content_facet.applicable_errata
        # Reload to clear cached association - subscription_facet is destroyed, so uuid is nil
        assert_nil @host.reload.subscription_facet&.uuid
      end

      def test_unregister_host_retains_build_profile_when_setting_enabled
        ::Host::Managed.any_instance.stubs(:update_candlepin_associations)
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                    :lifecycle_environment => @library, :organization => @content_view.organization)
        kickstart_repo = katello_repositories(:fedora_17_x86_64)
        pulp3_proxy = FactoryBot.create(:smart_proxy, :with_pulp3)
        @host.content_facet.update(:kickstart_repository_id => kickstart_repo.id, :content_source_id => pulp3_proxy.id)

        original_cvenvs = @host.content_facet.content_view_environments.dup
        original_ks_repo_id = @host.content_facet.kickstart_repository_id
        original_content_source = @host.content_facet.content_source

        Setting[:retain_build_profile_upon_unregistration] = true
        assert Setting[:retain_build_profile_upon_unregistration]

        ::Katello::Resources::Candlepin::Consumer.expects(:destroy)

        ::Katello::RegistrationManager.unregister_host(@host, unregistering: true)

        # Verify provisioning information is retained
        assert_equal original_cvenvs, @host.content_facet.content_view_environments
        assert_equal original_ks_repo_id, @host.content_facet.kickstart_repository_id
        assert_equal original_content_source, @host.content_facet.content_source
        # Verify other data is still cleared as expected
        assert_empty @host.content_facet.bound_repositories
        assert_empty @host.content_facet.applicable_errata
        # Reload to clear cached association - subscription_facet is destroyed, so uuid is nil
        assert_nil @host.reload.subscription_facet&.uuid
      end

      def test_re_register_host_preserves_build_profile_regardless_of_setting # rubocop:disable Metrics/AbcSize
        # Setup existing host with content facet
        ::Host::Managed.any_instance.stubs(:update_candlepin_associations)
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                    :lifecycle_environment => @library, :organization => @content_view.organization)
        kickstart_repo = katello_repositories(:fedora_17_x86_64)
        pulp3_proxy = FactoryBot.create(:smart_proxy, :with_pulp3)
        @host.content_facet.update(:kickstart_repository_id => kickstart_repo.id, :content_source_id => pulp3_proxy.id)

        # Store original values
        original_cvenvs = @host.content_facet.content_view_environments.dup
        original_ks_repo_id = @host.content_facet.kickstart_repository_id
        original_content_source = @host.content_facet.content_source

        # Set the setting to false to verify that re-registration preserves data regardless
        Setting[:retain_build_profile_upon_unregistration] = false
        refute Setting[:retain_build_profile_upon_unregistration]

        # Mock the necessary methods for re-registration
        ::Katello::RegistrationManager.expects(:get_uuid).returns("fake-uuid-from-katello")
        ::Katello::Resources::Candlepin::Consumer.expects(:destroy)
        ::Katello::Resources::Candlepin::Consumer.expects(:create).with([@content_view_environment.cp_id], rhsm_params, [], @content_view.organization).returns('uuid' => 'fake-uuid-from-katello')
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_hypervisor).twice
        ::Katello::Host::SubscriptionFacet.any_instance.expects(:update_guests).twice
        ::Host::Managed.any_instance.stubs(:refresh_statuses)

        # Perform re-registration (this should call unregister_host internally with preserve_for_provisioning: true)
        ::Katello::RegistrationManager.register_host(@host, rhsm_params, [@content_view_environment])

        # Verify provisioning information is preserved despite setting being false
        # This verifies that preserve_for_provisioning: true overrides the setting during re-registration
        assert_equal original_cvenvs, @host.content_facet.content_view_environments
        assert_equal original_ks_repo_id, @host.content_facet.kickstart_repository_id
        assert_equal original_content_source, @host.content_facet.content_source
        # Verify other data is still cleared as expected during unregistration
        assert_empty @host.content_facet.bound_repositories
        assert_empty @host.content_facet.applicable_errata
        assert_equal 'fake-uuid-from-katello', @host.subscription_facet.uuid
      end

      def test_destroy_host_not_found
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                   :lifecycle_environment => @library, :organization => @content_view.organization)

        ::Host.expects(:find).returns(@host)
        ::Katello::Resources::Candlepin::Consumer.expects(:destroy).raises(HttpResource::HttpError.new(message: 'Not found', code: '404', service_code: ''))

        @host.expects(:destroy).returns(true)

        ::Katello::RegistrationManager.unregister_host(@host)
      end

      def test_destroy_host_organization_delete
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                   :lifecycle_environment => @library, :organization => @content_view.organization)

        ::Katello::Resources::Candlepin::Consumer.expects(:destroy).never

        @host.expects(:destroy).never

        ::Katello::RegistrationManager.unregister_host(@host, :organization_destroy => true)
      end

      def test_unregister_host_dead_candlepin
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                   :lifecycle_environment => @library, :organization => @content_view.organization)

        ::Katello::Resources::Candlepin::Consumer.expects(:destroy).raises(Exception)

        assert_raises(Exception) do
          ::Katello::RegistrationManager.unregister_host(@host, :unregistering => true)
        end
      end

      def test_registration_dead_candlepin
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @library.organization)

        ::Host.expects(:find).returns(new_host)
        new_host.expects(:destroy)
        ::Katello::Resources::Candlepin::Consumer.expects(:create).with([@content_view_environment.cp_id], rhsm_params, [], @library.organization).raises("uhoh!")

        assert_raises(Exception) do
          ::Katello::RegistrationManager.register_host(new_host, rhsm_params, [@content_view_environment])
        end
      end

      def test_registration_dead_candlepin_clears_cache
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @library.organization)

        ::Host.expects(:find).returns(new_host)
        new_host.stubs(:destroy)
        ::Katello::Resources::Candlepin::Consumer.expects(:create).raises("uhoh!")
        ::Katello::Resources::Candlepin::CandlepinPing.expects(:clear_cache).once

        assert_raises(Exception) do
          ::Katello::RegistrationManager.register_host(new_host, rhsm_params, [@content_view_environment])
        end
      end

      def test_import_critical_registration_facts_imports_critical_subset
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @org)
        critical_facts = {'distribution.name' => 'RHEL', 'distribution.version' => '9.2', 'uname.machine' => 'x86_64'}
        all_facts = critical_facts.merge('network.hostname' => 'foobar.example.com')

        ::Katello::RegistrationManager.expects(:get_uuid).returns('fake-uuid')
        ::Katello::Resources::Candlepin::Consumer.expects(:create).returns({'uuid' => 'fake-uuid'}.with_indifferent_access)
        ::Katello::Host::SubscriptionFacet.any_instance.stubs(:update_hypervisor)
        ::Katello::Host::SubscriptionFacet.any_instance.stubs(:update_guests)
        ::Host::Managed.any_instance.stubs(:refresh_statuses)

        ::Katello::Host::SubscriptionFacet.expects(:update_facts).with(new_host, critical_facts, additive: true)

        ::Katello::RegistrationManager.register_host(new_host, rhsm_params.merge(:facts => all_facts), [@content_view_environment])
      end

      def test_import_critical_registration_facts_skips_when_no_critical_facts_present
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @org)
        non_critical_facts = {'network.hostname' => 'foobar.example.com'}

        ::Katello::RegistrationManager.expects(:get_uuid).returns('fake-uuid')
        ::Katello::Resources::Candlepin::Consumer.expects(:create).returns({'uuid' => 'fake-uuid'}.with_indifferent_access)
        ::Katello::Host::SubscriptionFacet.any_instance.stubs(:update_hypervisor)
        ::Katello::Host::SubscriptionFacet.any_instance.stubs(:update_guests)
        ::Host::Managed.any_instance.stubs(:refresh_statuses)

        ::Katello::Host::SubscriptionFacet.expects(:update_facts).never

        ::Katello::RegistrationManager.register_host(new_host, rhsm_params.merge(:facts => non_critical_facts), [@content_view_environment])
      end

      def test_import_critical_registration_facts_failure_aborts_registration
        new_host = ::Host::Managed.new(:name => 'foobar.example.com', :managed => false, :organization => @org)
        critical_facts = {'distribution.name' => 'RHEL', 'uname.machine' => 'x86_64'}

        ::Katello::RegistrationManager.expects(:get_uuid).returns('fake-uuid')
        ::Katello::Resources::Candlepin::Consumer.expects(:create).returns({'uuid' => 'fake-uuid'}.with_indifferent_access)
        ::Katello::Host::SubscriptionFacet.any_instance.stubs(:update_hypervisor)
        ::Katello::Host::SubscriptionFacet.any_instance.stubs(:update_guests)
        ::Host::Managed.any_instance.stubs(:refresh_statuses)
        ::Katello::RegistrationManager.expects(:remove_partially_registered_new_host).with(new_host).once
        ::Katello::Resources::Candlepin::CandlepinPing.expects(:clear_cache).never

        ::Katello::Host::SubscriptionFacet.expects(:update_facts).raises(StandardError, 'db failure')

        assert_raises(StandardError, 'db failure') do
          ::Katello::RegistrationManager.register_host(new_host, rhsm_params.merge(:facts => critical_facts), [@content_view_environment])
        end
      end

      # this case can only happen if candlepin/pulp dies after the host is unregistered, but before it's re-registered.
      def test_registration_existing_host_dead_backend_service
        # Only called once from before_update callback, not from setter (SAT-36519 fix)
        ::Host::Managed.any_instance.stubs(:update_candlepin_associations).once
        @host = FactoryBot.create(:host, :with_content, :with_subscription, :content_view => @content_view,
                                   :lifecycle_environment => @library, :organization => @content_view.organization)
        @host.content_facet.expects(:destroy).never
        @host.expects(:destroy).never

        ::Katello::RegistrationManager.expects(:remove_host_artifacts).twice # once on original unregister, once again after failure during re-reg
        ::Katello::RegistrationManager.expects(:remove_partially_registered_new_host).never
        ::Katello::Resources::Candlepin::Consumer.expects(:create).with([@content_view_environment.cp_id], rhsm_params, [], @content_view.organization).raises("uhoh!")
        ::Katello::Resources::Candlepin::Consumer.expects(:destroy)

        assert_raises(Exception) do
          ::Katello::RegistrationManager.register_host(@host, rhsm_params, [@content_view_environment])
        end
      end

      def test_reregistration_preserves_interface_identity_and_imports_addresses # rubocop:disable Metrics/MethodLength
        stub_interface_registration_dependencies
        host = new_interface_registration_host

        facts = interface_registration_os_facts.merge(
          'net.interface.enp1s0.mac_address' => '02:00:00:00:00:10',
          'net.interface.enp1s0.ipv4_address' => '192.0.2.10',
          'net.interface.enp1s0.ipv6_address.global' => '2001:db8::10',

          # The bond member reports the bond's current MAC and its own permanent MAC.
          'net.interface.enp2s0.mac_address' => '02:00:00:00:00:20',
          'net.interface.enp2s0.permanent_mac_address' => '02:00:00:00:00:11',

          'net.interface.bond0.mac_address' => '02:00:00:00:00:20',
          'net.interface.bond0.ipv4_address' => '198.51.100.20',
          'net.interface.bond0.ipv6_address.global' => '2001:db8:1::20'
        )

        register_with_interface_facts(host, facts)

        original_ids = host.reload.interfaces.pluck(:identifier, :id).to_h
        assert_equal %w[bond0 enp1s0 enp2s0], original_ids.keys.sort

        assert_interface_addresses(
          host, 'enp1s0',
          '02:00:00:00:00:10', '192.0.2.10', '2001:db8::10'
        )
        assert_interface_addresses(
          host, 'enp2s0',
          '02:00:00:00:00:11', nil, nil
        )
        assert_interface_addresses(
          host, 'bond0',
          '02:00:00:00:00:20', '198.51.100.20', '2001:db8:1::20'
        )

        # Changed addresses prove that the second registration imports fresh facts.
        # Merely checking unchanged addresses could pass if that import were skipped.
        updated_facts = facts.merge(
          'net.interface.enp1s0.ipv4_address' => '192.0.2.30',
          'net.interface.enp1s0.ipv6_address.global' => '2001:db8::30',
          'net.interface.bond0.ipv4_address' => '198.51.100.40',
          'net.interface.bond0.ipv6_address.global' => '2001:db8:1::40'
        )

        register_with_interface_facts(host, updated_facts)

        assert_equal original_ids, host.reload.interfaces.pluck(:identifier, :id).to_h

        assert_interface_addresses(
          host, 'enp1s0',
          '02:00:00:00:00:10', '192.0.2.30', '2001:db8::30'
        )
        assert_interface_addresses(
          host, 'enp2s0',
          '02:00:00:00:00:11', nil, nil
        )
        assert_interface_addresses(
          host, 'bond0',
          '02:00:00:00:00:20', '198.51.100.40', '2001:db8:1::40'
        )
      end

      def test_registration_imports_dotted_interface_names_and_defers_unrelated_facts
        stub_interface_registration_dependencies
        host = new_interface_registration_host

        critical_facts = interface_registration_os_facts.merge(
          'net.interface.enp1s0.mac_address' => '02:00:00:00:00:10',
          'net.interface.enp1s0.ipv4_address' => '192.0.2.10',

          'net.interface.enp1s0.100.mac_address' => '02:00:00:00:00:10',
          'net.interface.enp1s0.100.ipv4_address' => '192.0.2.100',
          'net.interface.enp1s0.100.ipv6_address.global' => '2001:db8::100',

          # This verifies selection of the host-scope fact without creating a loopback NIC.
          'net.interface.lo.ipv6_address.host' => '::1'
        )

        deferred_facts = {
          'network.hostname' => host.name,
          'memory.memtotal' => '8388608',
          'net.interface.enp1s0.100.ipv4_address_list' => '192.0.2.100',
          'net.interface.enp1s0.100.ipv4_broadcast' => '192.0.2.255',
          'net.interface.enp1s0.100.ipv4_netmask' => '255.255.255.0',
          'net.interface.enp1s0.100.ipv6_address.global_list' => '2001:db8::100',
          'net.interface.enp1s0.100.ipv6_address.link' => 'fe80::100',
          'net.interface.enp1s0.100.ipv6_netmask.global' => '64',

          # Near matches must also remain deferred.
          'other.net.interface.enp1s0.mac_address' => '02:00:00:00:00:99',
          'net.interface.enp1s0.100.mac_address.extra' => '02:00:00:00:00:99',
        }

        register_with_interface_facts(host, critical_facts.merge(deferred_facts))

        assert_equal(
          %w[enp1s0 enp1s0.100],
          host.reload.interfaces.order(:identifier).pluck(:identifier)
        )

        vlan = host.interfaces.find_by!(identifier: 'enp1s0.100')
        assert vlan.virtual?
        assert_equal 'enp1s0', vlan.attached_to
        assert_equal '100', vlan.tag

        assert_interface_addresses(
          host, 'enp1s0.100',
          '02:00:00:00:00:10', '192.0.2.100', '2001:db8::100'
        )

        # RHSM fact names are stored with "::" separators, including dots within
        # interface names. Structured parent facts may also be present.
        stored_facts = host.rhsm_fact_values.pluck('fact_names.name', :value).to_h

        critical_facts.each do |name, value|
          stored_name = name.split('.').join('::')
          assert_equal value, stored_facts[stored_name], "Missing or incorrect fact: #{name}"
        end

        deferred_facts.each_key do |name|
          stored_name = name.split('.').join('::')
          refute stored_facts.key?(stored_name), "Unexpected registration-time fact: #{name}"
        end
      end # rubocop:enable Metrics/MethodLength

      private

      def stub_interface_registration_dependencies
        Setting[:ignore_puppet_facts_for_provisioning] = false
        Setting[:ignored_interface_identifiers] = ['lo']
        # Setting[:excluded_facts] = []
        FactImporter.stubs(:excluded_facts_regex).returns(Regexp.union)

        @interface_registration_uuid = SecureRandom.uuid

        ::Katello::Resources::Candlepin::Consumer.stubs(:create).returns(
          {'uuid' => @interface_registration_uuid}.with_indifferent_access
        )
        ::Katello::Resources::Candlepin::Consumer.stubs(:destroy)
        ::Katello::Resources::Candlepin::Consumer.stubs(:update)

        ::Katello::Host::SubscriptionFacet.any_instance.stubs(:update_hypervisor)
        ::Katello::Host::SubscriptionFacet.any_instance.stubs(:update_guests)
        ::Katello::Host::ContentFacet.any_instance.stubs(:calculate_and_import_applicability)
        ::Host::Managed.any_instance.stubs(:refresh_statuses)

        # Keep primary-interface selection deterministic.
        Resolv::DNS.any_instance.stubs(:getnames).returns([])
      end

      def new_interface_registration_host
        ::Host::Managed.new(
          name: 'registration-interfaces.example.com',
          organization: @org,
          location: taxonomies(:location1),
          managed: false,
          build: false
        )
      end

      def interface_registration_os_facts
        {
          'distribution.name' => 'Red Hat Enterprise Linux',
          'distribution.version' => '10.0',
          'uname.machine' => 'x86_64',
        }
      end

      def register_with_interface_facts(host, facts)
        consumer_params = {
          name: host.name,
          uuid: @interface_registration_uuid,
          type: 'system',
          facts: facts,
        }.with_indifferent_access

        ::Katello::RegistrationManager.register_host(
          host, consumer_params, [@content_view_environment]
        )
      end

      def assert_interface_addresses(host, identifier, mac, ipv4, ipv6)
        interface = host.reload.interfaces.find_by!(identifier: identifier)

        assert_equal(
          [mac, ipv4, ipv6],
          [interface.mac, interface.ip, interface.ip6],
          "Unexpected addresses for #{identifier}"
        )
      end
    end # rubocop:enable Metrics/ClassLength

    class CheckRegistrationServicesTest < ActiveSupport::TestCase
      def test_delegates_to_candlepin_ping
        Katello::Resources::Candlepin::CandlepinPing.expects(:ok?).returns(true)
        assert Katello::RegistrationManager.check_registration_services
      end

      def test_returns_false_when_candlepin_not_ok
        Katello::Resources::Candlepin::CandlepinPing.expects(:ok?).returns(false)
        refute Katello::RegistrationManager.check_registration_services
      end
    end
  end
end
