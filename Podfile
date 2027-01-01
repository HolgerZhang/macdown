minimum_macos = '12.0'
platform :osx, minimum_macos

source 'https://github.com/MacDownApp/cocoapods-specs.git'  # Patched libraries.
source 'https://cdn.cocoapods.org/'

project 'MacDown.xcodeproj'

inhibit_all_warnings!

target "MacDown" do
  pod 'handlebars-objc', '~> 1.4'
  pod 'hoedown', '3.0.7', :inhibit_warnings => false
  pod 'JJPluralForm', '~> 2.1'
  pod 'LibYAML', '~> 0.1'
  pod 'M13OrderedDictionary', '~> 1.1'
  pod 'MASPreferences', '~> 1.3'
  pod 'Sparkle', '~> 2.9.0', :inhibit_warnings => false

  pod 'PAPreferences', '~> 0.4'

  target "MacDownTests" do
    inherit! :search_paths
  end
end

target "MacDownQuickLook" do
  pod 'hoedown', '3.0.7', :inhibit_warnings => false
end

target "macdown-cmd" do
  pod 'GBCli', '~> 1.1'
end

post_install do |installer|
  # Both the application and the Quick Look extension use the same parser.
  patch = File.expand_path('Dependency/hoedown-3.0.7.patch', __dir__)
  src = installer.sandbox.root.join('hoedown', 'src')
  cmd = ['/usr/bin/patch', '-f', '-s', '-F', '0', '-p1', '-d', src.to_s, '-i', patch]
  if system(*cmd, '-C', out: File::NULL)
    raise 'Could not patch hoedown' unless system(*cmd)
  elsif !system(*cmd, '-C', '-R', out: File::NULL)
    raise 'Unexpected hoedown sources. Reinstall hoedown 3.0.7.'
  end

  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['MACOSX_DEPLOYMENT_TARGET'] = minimum_macos
    end
  end
end
