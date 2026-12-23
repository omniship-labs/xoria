# Gives each target of the exported Xcode project its own App Store
# provisioning profile, for testflight.yml's manual signing. A profile is
# made for one bundle id, so the app and its widget extension each need
# theirs; a profile passed to xcodebuild on the command line would go to
# every target.
#
#   ruby tools/ios/set_profiles.rb build/ios dev.omniship.xoria="Profile A" \
#       dev.omniship.xoria.widgets="Profile B"
#
# A target whose bundle id isn't named keeps its settings.

require "xcodeproj"

dir, *pairs = ARGV
abort "usage: ruby tools/ios/set_profiles.rb <folder holding Xoria.xcodeproj> <bundle id>=<profile name> ..." if dir.nil? || pairs.empty?
profiles = pairs.to_h { |pair| pair.split("=", 2) }

project = Xcodeproj::Project.open(File.join(dir, "Xoria.xcodeproj"))
project.targets.each do |target|
  target.build_configurations.each do |config|
    s = config.build_settings
    name = profiles[s["PRODUCT_BUNDLE_IDENTIFIER"]]
    next if name.nil? || name.empty?
    s["CODE_SIGN_STYLE"] = "Manual"
    s["PROVISIONING_PROFILE_SPECIFIER"] = name
    puts "set_profiles: #{target.name} (#{config.name}) signs with \"#{name}\""
  end
end
project.save
