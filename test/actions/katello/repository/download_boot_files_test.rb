require 'katello_test_helper'

module Katello
  class DownloadBootFilesTest < ActiveSupport::TestCase
    def setup
      @action = ::Actions::Katello::Repository::DownloadBootFiles.allocate
      @output = {}
      @action.stubs(:input).returns(id: 3)
      @action.stubs(:output).returns(@output)
      @repository = mock('Kickstart repository')
      @repository.stubs(redhat?: true, distribution_bootable?: true, distribution_arch: 'x86_64', unprotected: true)
      ::Katello::Repository.stubs(:find).with(3).returns(@repository)
      @proxies = mock('unscoped proxies')
      ::SmartProxy.stubs(:unscoped).returns(@proxies)
    end

    test 'dispatches the boot ISO from primary content to its TFTP proxy' do
      content_source = mock('primary content source')
      ::SmartProxy.expects(:pulp_primary!).returns(content_source)
      expect_download(content_source, [{ accepted: true, request_count: 1 }])

      @action.run

      assert_equal 1, @output[:boot_file_download][:results].first[:request_count]
    end

    test 'dispatches an ARM repository when Foreman supports its boot files' do
      @repository.stubs(:distribution_arch).returns('aarch64')
      content_source = mock('ARM content source')
      ::SmartProxy.expects(:pulp_primary!).returns(content_source)
      expect_download(content_source, [{ accepted: true, request_count: 1 }], architecture: 'aarch64')

      @action.run

      assert_equal 1, @output[:boot_file_download][:results].first[:request_count]
    end

    test 'skips an ARM repository when Foreman has no boot files for it' do
      @repository.stubs(:distribution_arch).returns('aarch64')
      content_source = mock('ARM content source')
      expect_tftp_proxies(content_source, [stub(id: 7, hostname: 'content.example.test')])
      ::SmartProxy.expects(:pulp_primary!).returns(content_source)
      expect_boot_files('aarch64', nil)
      ::Foreman::BootloaderUniverse::Download.expects(:new).never

      @action.run

      assert_empty @output
    end

    test 'uses the Capsule copy of the repository and reports proxy rejection' do
      @action.stubs(:input).returns(id: 3, capsule_id: 5)
      content_source = mock('Capsule content source')
      @proxies.expects(:find).with(5).returns(content_source)
      ::SmartProxy.expects(:pulp_primary!).never
      expect_download(content_source, [{ accepted: false, error: 'Proxy rejected the request' }])

      error = assert_raises(RuntimeError) { @action.run }

      assert_equal 'Proxy rejected the request', error.message
    end

    test 'skips custom repositories that could publish boot files for the same OS' do
      @repository.stubs(:redhat?).returns(false)
      ::SmartProxy.expects(:pulp_primary!).never

      @action.run

      assert_empty @output
    end

    test 'skips protected repositories' do
      @repository.stubs(:unprotected).returns(false)
      ::SmartProxy.expects(:pulp_primary!).never

      @action.run

      assert_empty @output
    end

    test 'skips a content source with no colocated TFTP proxy' do
      content_source = mock('content source without TFTP')
      expect_tftp_proxies(content_source, [])
      ::SmartProxy.expects(:pulp_primary!).returns(content_source)
      ::Foreman::BootloaderUniverse::Download.expects(:new).never

      @action.run

      assert_empty @output
    end

    test 'selects a capable proxy after an incapable colocated proxy' do
      content_source = mock('content source')
      ::SmartProxy.expects(:pulp_primary!).returns(content_source)
      incapable = stub(id: 6, hostname: 'content.example.test')
      expect_download(content_source, [{ accepted: true, request_count: 1 }], preceding_proxies: [incapable])

      @action.run

      assert_equal 1, @output[:boot_file_download][:results].first[:request_count]
    end

    test 'skips when no colocated TFTP proxy is capable' do
      content_source = mock('content source')
      ::SmartProxy.expects(:pulp_primary!).returns(content_source)
      proxies = [stub(id: 6, hostname: 'content.example.test'), stub(id: 7, hostname: 'content.example.test')]
      expect_tftp_proxies(content_source, proxies)
      os = expect_boot_files('x86_64', { kernel: 'vmlinuz', initrd: 'initrd.img' })
      proxies.each do |proxy|
        ::Foreman::BootloaderUniverse::Download.expects(:universe_capable?).with(proxy, os).returns(false)
      end
      ::Foreman::BootloaderUniverse::Download.expects(:new).never

      @action.run

      assert_empty @output
    end

    private

    def expect_tftp_proxies(content_source, proxies)
      content_source.stubs(:hostname).returns('content.example.test')
      @proxies.expects(:with_features).with('TFTP').returns(proxies)
    end

    def expect_download(content_source, results, architecture: 'x86_64', preceding_proxies: [])
      tftp = stub(id: 7, hostname: 'content.example.test')
      os = expect_boot_files(architecture, { kernel: 'vmlinuz', initrd: 'initrd.img' })
      expect_tftp_proxies(content_source, preceding_proxies + [tftp])
      @repository.expects(:full_path).with(content_source, true).returns('http://content.example.test/pulp/content/rhel/')
      download = ::Foreman::BootloaderUniverse::Download
      preceding_proxies.each do |proxy|
        download.expects(:universe_capable?).with(proxy, os).returns(false)
      end
      download.expects(:universe_capable?).with(tftp, os).returns(true)
      expectation = download.expects(:new).with do |args|
        source = args[:source]
        arch = source.architectures.first
        args[:operatingsystem] == os && args[:smart_proxy_ids] == [7] && arch.name == architecture &&
          source.prefix_for(arch) == 'http://content.example.test/pulp/content/rhel/'
      end
      expectation.returns(stub(call: { results: results }))
    end

    def expect_boot_files(architecture, boot_files)
      os = ::Redhat.new(name: 'RedHat', major: '9', minor: '6')
      ::User.expects(:as_anonymous_admin).yields
      ::Redhat.expects(:find_or_create_operating_system).with(@repository).returns(os)
      os.expects(:bootloader_universe_boot_files).with { |arch| arch.name == architecture }.returns(boot_files)
      os
    end
  end
end
