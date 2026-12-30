#!/usr/bin/env ruby
# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'
require 'xcodeproj'

# StoreKitTest needs an application host. Keep the mock catalog and test host
# entirely separate from the shipped targets and their signing settings.
def make_host(mac)
  FileUtils.cp(File.expand_path('../../Apps/Shared/KakaStore.swift', __dir__), '.')
  FileUtils.cp(%w[PassLock.storekit KakaStoreTests.swift].map { |file| File.join(__dir__, file) }, '.')
  # Remove both StoreKit representations of the offer in a disposable copy.
  catalog = JSON.parse(File.read('PassLock.storekit'))
  annual = catalog.fetch('subscriptionGroups').first.fetch('subscriptions').first
  annual.delete('introductoryOffer')
  annual['introductoryOffers'] = []
  File.write('PassLockNoTrial.storekit', JSON.pretty_generate(catalog))
  { 'monthly' => 'P1M', 'seasonly' => 'P3M' }.each do |sku, period|
    annual['productID'] = "com.SecretVault.www.#{sku}"
    annual['recurringSubscriptionPeriod'] = period
    File.write("PassLock-#{sku}.storekit", JSON.pretty_generate(catalog))
  end
  no_sharing = JSON.parse(File.read('PassLock.storekit'))
  no_sharing.fetch('products').each { |product| product['familyShareable'] = false }
  File.write('PassLockNoSharing.storekit', JSON.pretty_generate(no_sharing))
  File.write('Host.swift', <<~SWIFT)
    import SwiftUI
    @main struct Host: App {
        var body: some Scene { WindowGroup { Text("Local StoreKit tests") } }
    }
  SWIFT

  project = Xcodeproj::Project.new('StoreTests.xcodeproj')
  platform = mac ? :osx : :ios
  app = project.new_target(:application, 'PassLock', platform, mac ? '14.0' : '15.0')
  tests = project.new_target(:unit_test_bundle, 'StoreTests', platform, mac ? '14.0' : '17.0')
  [app, tests].each do |target|
    target.build_configurations.each do |config|
      settings = config.build_settings
      settings['GENERATE_INFOPLIST_FILE'] = 'YES'
      settings['PRODUCT_BUNDLE_IDENTIFIER'] = "org.example.PassLockStoreTests.#{target.name}"
      settings['PRODUCT_NAME'] = '$(TARGET_NAME)'
      settings['SWIFT_VERSION'] = '5.0'
      settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = '$(inherited) PASSLOCK_STOREKIT_TEST_HOST'
      settings['ENABLE_TESTABILITY'] = 'YES'
      if mac
        settings['CODE_SIGN_IDENTITY'] = '-'
      else
        settings['INFOPLIST_KEY_UILaunchScreen_Generation'] = 'YES'
        settings['INFOPLIST_KEY_UIApplicationSceneManifest_Generation'] = 'YES'
      end
      next unless target == tests

      executable = mac ? 'Contents/MacOS/PassLock' : 'PassLock'
      settings['TEST_HOST'] = "$(BUILT_PRODUCTS_DIR)/PassLock.app/#{executable}"
      settings['BUNDLE_LOADER'] = '$(TEST_HOST)'
    end
    target.frameworks_build_phase.files.to_a.each(&:remove_from_project)
  end
  tests.add_dependency(app)
  tests.add_file_references([project.new_file('KakaStoreTests.swift')])
  app.add_file_references(%w[Host.swift KakaStore.swift].map { |file| project.new_file(file) })
  Dir.glob('PassLock*.storekit').each do |file|
    app.resources_build_phase.add_file_reference(project.new_file(file))
  end
  scheme = Xcodeproj::XCScheme.new
  scheme.add_build_target(app)
  scheme.add_test_target(tests)
  scheme.set_launch_target(app)
  scheme.save_as(project.path, 'StoreTests', true)
  project.save
end

abort 'Usage: ruby Tests/StoreKit/run.rb [--macos]' unless ARGV.empty? || ARGV == ['--macos']
mac = ARGV.include?('--macos')
Dir.mktmpdir('PassLockStoreTests') do |dir|
  Dir.chdir(dir) do
    make_host(mac)
    destination = 'platform=macOS'
    unless mac
      type = ENV.fetch('DEVICE_TYPE', 'com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro')
      id, status = Open3.capture2('xcrun', 'simctl', 'create', "PassLockStoreTests-#{Process.pid}", type)
      id.strip!
      abort 'Unable to create an isolated iPhone simulator.' unless status.success? && id.match?(/\A[0-9A-Fa-f-]{36}\z/)
      destination = "platform=iOS Simulator,id=#{id}"
    end

    begin
      # Start a fresh test host for each scenario. Resetting a StoreKit session
      # cannot reset the app's in-memory products and transaction observers.
      %w[testCatalogAndEntitlementLifecycle testAnnualWithoutIntroductoryOffer
         testPendingApproval testFamilySharingUnavailable
         testLegacyMonthly testLegacyQuarterly].each do |test|
        puts "Running #{test}"
        selectors = ["-only-testing:StoreTests/KakaStoreTests/#{test}"]
        if test == 'testCatalogAndEntitlementLifecycle'
          selectors << '-only-testing:StoreTests/KakaStoreTests/testDelayedEntitlementDelivery'
          selectors << '-only-testing:StoreTests/KakaStoreTests/testPremiumGrant'
        end
        system('xcodebuild', '-project', 'StoreTests.xcodeproj', '-scheme', 'StoreTests',
               '-configuration', 'Debug', '-destination', destination,
               '-derivedDataPath', File.join(dir, 'Build'), '-parallel-testing-enabled', 'NO',
               *selectors, 'test', exception: true)
      end
      puts 'PassLock StoreKit tests passed.'
    ensure
      unless mac
        system('xcrun', 'simctl', 'shutdown', id)
        system('xcrun', 'simctl', 'delete', id)
      end
    end
  end
end
