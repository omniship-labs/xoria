# Adds Xoria's native extension targets to the Xcode project Godot exported
# for iPhone and iPad (issue #297).
#
# Godot writes one app target. Widgets (and later Live Activities) need an
# app extension beside it, which Godot can't make, so CI runs this right
# after the export:
#
#   ruby tools/ios/add_targets.rb build/ios
#
# For each target under addons/xoria_native/ios/ (the widgets, the iMessage
# game, the App Clip) it copies the folder into the project, adds a target
# built from its Swift files, Info.plist and entitlements, and embeds the
# product in the app (Embed Foundation Extensions, or Embed App Clips). The extension takes the app's team, version and build number,
# so the two always match as Apple requires.
#
# It also gives the app and the App Clip the layered Liquid Glass icon
# (addons/xoria_native/ios/Icon/AppIcon.icon, issue #561). Xcode uses it
# instead of the flat icon of the same name in their asset catalogs, and makes
# the older-style pictures for iOS 18 and earlier from it.
#
# Needs the xcodeproj gem (the library CocoaPods uses). Running it twice on
# the same project changes nothing the second time.

require "fileutils"
require "xcodeproj"

ROOT = File.expand_path("../..", __dir__)
NATIVE = File.join(ROOT, "addons", "xoria_native", "ios")

# One entry per extension. dir: the folder under addons/xoria_native/ios.
# type: the Xcode product type. shared: folders of Swift files (from the repo
# root) compiled into the extension too, such as XoriaKit's rules.
# app_icon: the asset catalog's icon set for the extension's own icon.
# app_clip: embedded as the app's App Clip, and the app's entitlements name it.
EXTENSIONS = [
  {
    name: "XoriaWidgets",
    dir: "XoriaWidgets",
    type: :app_extension,
    bundle_id: "dev.omniship.xoria.widgets",
    # WidgetKit's containerBackground and interactive widgets need iOS 17;
    # the app itself still runs on older versions, without the widgets.
    deployment_target: "17.0",
  },
  {
    # The iMessage game (issue #308): plays with XoriaKit's rules, no Godot.
    name: "XoriaMessages",
    dir: "XoriaMessages",
    type: :messages_extension,
    bundle_id: "dev.omniship.xoria.messages",
    deployment_target: "17.0",
    shared: ["native/XoriaKit/Sources/XoriaKit", "addons/xoria_native/ios/XoriaShared"],
    app_icon: "iMessage App Icon",
  },
  {
    # The App Clip (issue #311): opens a friend's invite link and plays the
    # online game natively, with the same board as the iMessage game.
    name: "XoriaClip",
    dir: "XoriaClip",
    type: :application_on_demand_install_capable,
    bundle_id: "dev.omniship.xoria.Clip",
    deployment_target: "17.0",
    shared: ["native/XoriaKit/Sources/XoriaKit", "addons/xoria_native/ios/XoriaShared"],
    app_icon: "AppIcon",
    app_clip: true,
  },
].freeze

APP_TARGET = "Xoria"

# The layered app icon, and the targets that wear it. Its name matches their
# ASSETCATALOG_COMPILER_APPICON_NAME. The iMessage game keeps its sticker icon.
LAYERED_ICON = File.join(NATIVE, "Icon", "AppIcon.icon")
ICON_TARGETS = [APP_TARGET, "XoriaClip"].freeze

def fail!(message)
  warn "add_targets: #{message}"
  exit 1
end

# The setting the app target uses for Release (else Debug, else nil).
def app_setting(app, key)
  %w[Release Debug].each do |config|
    value = app.build_settings(config)[key] rescue nil
    return value if value && !value.to_s.empty?
  end
  nil
end

# The app names its App Clip in its own entitlements (Associated App Clip App
# Identifiers), as Xcode does when it adds an App Clip.
APPCLIP_KEY = "com.apple.developer.associated-appclip-app-identifiers"

def name_app_clip(export_dir, app, bundle_id)
  path = app_setting(app, "CODE_SIGN_ENTITLEMENTS")
  fail!("the app has no entitlements file to name its App Clip in") unless path
  file = File.join(export_dir, path)
  fail!("no #{file}") unless File.file?(file)
  text = File.read(file)
  return if text.include?(APPCLIP_KEY)
  entry = "\t<key>#{APPCLIP_KEY}</key>\n\t<array>\n\t\t<string>$(AppIdentifierPrefix)#{bundle_id}</string>\n\t</array>\n"
  at = text.rindex("</dict>") or fail!("#{file} isn't a property list")
  File.write(file, text.insert(at, entry))
end

# An App Clip must ask for the same device capabilities as its app, or Xcode
# refuses to archive it. Godot writes the app's (the A12 chip Metal needs), so
# they are copied from there and not kept a second time in the clip's file.
CAPABILITIES = %r{[ \t]*<key>UIRequiredDeviceCapabilities</key>\s*(?:<array\s*/>|<array>.*?</array>)\n?}m

def match_capabilities(export_dir, app, plist)
  path = app_setting(app, "INFOPLIST_FILE")
  fail!("the app has no Info.plist to read its device capabilities from") unless path
  file = File.join(export_dir, path)
  fail!("no #{file}") unless File.file?(file)
  entry = File.read(file)[CAPABILITIES]
  return unless entry
  text = File.read(plist).sub(CAPABILITIES, "")
  at = text.rindex("</dict>") or fail!("#{plist} isn't a property list")
  File.write(plist, text.insert(at, entry.chomp + "\n"))
end

def add_extension(project, app, export_dir, ext)
  if project.targets.any? { |t| t.name == ext[:name] }
    puts "add_targets: #{ext[:name]} is already in the project"
    return
  end

  source = File.join(NATIVE, ext[:dir])
  fail!("no folder #{source}") unless File.directory?(source)
  dest = File.join(export_dir, ext[:name])
  FileUtils.rm_rf(dest)
  FileUtils.cp_r(source, dest)
  # Godot's import files and the editor's .uid files aren't Xcode's business.
  # .gdignore keeps Godot from importing the widget pictures as game textures.
  Dir.glob(File.join(dest, "**", "{*.uid,*.import,.gdignore}"), File::FNM_DOTMATCH).each { |f| File.delete(f) }
  # Shared Swift (XoriaKit) is copied in beside the extension's own files and
  # built into the same module, so it needs no import.
  (ext[:shared] || []).each do |dir|
    from = File.join(ROOT, dir)
    fail!("no folder #{from}") unless File.directory?(from)
    into = File.join(dest, "Shared", File.basename(dir))
    FileUtils.mkdir_p(into)
    Dir.glob(File.join(from, "*.swift")).sort.each { |f| FileUtils.cp(f, into) }
  end

  target = project.new_target(ext[:type] || :app_extension, ext[:name], :ios, ext[:deployment_target],
                              project.products_group, :swift)
  group = project.main_group.new_group(ext[:name], ext[:name])

  swift = Dir.glob(File.join(dest, "**", "*.swift")).sort
  fail!("#{ext[:name]} has no Swift files") if swift.empty?
  refs = swift.map { |path| group.new_reference(path.delete_prefix("#{dest}/")) }
  target.add_file_references(refs)

  # Pictures (asset catalogs) are compiled into the extension's bundle.
  catalogs = Dir.glob(File.join(dest, "*.xcassets")).sort
  target.add_resources(catalogs.map { |path| group.new_reference(File.basename(path)) })

  plist = File.join(dest, "Info.plist")
  fail!("#{ext[:name]} has no Info.plist") unless File.file?(plist)
  group.new_reference("Info.plist")
  entitlements = File.join(dest, "#{ext[:name]}.entitlements")
  group.new_reference("#{ext[:name]}.entitlements") if File.file?(entitlements)

  target.build_configurations.each do |config|
    s = config.build_settings
    s["PRODUCT_NAME"] = ext[:name]
    s["PRODUCT_BUNDLE_IDENTIFIER"] = ext[:bundle_id]
    s["INFOPLIST_FILE"] = "#{ext[:name]}/Info.plist"
    s["CODE_SIGN_ENTITLEMENTS"] = "#{ext[:name]}/#{ext[:name]}.entitlements" if File.file?(entitlements)
    s["IPHONEOS_DEPLOYMENT_TARGET"] = ext[:deployment_target]
    s["TARGETED_DEVICE_FAMILY"] = "1,2"
    # The project-wide settings are Godot's, for the game: its linker flags
    # and a search through the whole project for frameworks. The extension
    # links only Apple's frameworks.
    s["OTHER_LDFLAGS"] = ""
    s["FRAMEWORK_SEARCH_PATHS"] = ""
    s["SWIFT_VERSION"] = "5.0"
    s["SKIP_INSTALL"] = "YES"
    s["ASSETCATALOG_COMPILER_APPICON_NAME"] = ext[:app_icon] if ext[:app_icon]
    s["LD_RUNPATH_SEARCH_PATHS"] = if ext[:app_clip]
                                     ["$(inherited)", "@executable_path/Frameworks"]
                                   else
                                     ["$(inherited)", "@executable_path/Frameworks",
                                      "@executable_path/../../Frameworks"]
                                   end
    # The same team, version and build number as the app.
    %w[DEVELOPMENT_TEAM MARKETING_VERSION CURRENT_PROJECT_VERSION CODE_SIGN_STYLE].each do |key|
      value = app_setting(app, key)
      s[key] = value if value
    end
  end

  # Built before the app, and copied into Xoria.app/PlugIns (an App Clip
  # into Xoria.app/AppClips).
  app.add_dependency(target)
  if ext[:app_clip]
    embed = app.copy_files_build_phases.find { |p| p.name == "Embed App Clips" } ||
            app.new_copy_files_build_phase("Embed App Clips")
    embed.symbol_dst_subfolder_spec = :products_directory
    embed.dst_path = "$(CONTENTS_FOLDER_PATH)/AppClips"
    name_app_clip(export_dir, app, ext[:bundle_id])
    match_capabilities(export_dir, app, plist)
  else
    embed = app.copy_files_build_phases.find { |p| p.name == "Embed Foundation Extensions" } ||
            app.new_copy_files_build_phase("Embed Foundation Extensions")
    embed.symbol_dst_subfolder_spec = :plug_ins
    embed.dst_path = ""
  end
  file = embed.add_file_reference(target.product_reference, true)
  file.settings = { "ATTRIBUTES" => ["RemoveHeadersOnCopy"] }

  puts "add_targets: added #{ext[:name]} (#{ext[:bundle_id]}, iOS #{ext[:deployment_target]}+, #{swift.size} Swift files, #{catalogs.size} asset catalogs)"
end

def add_layered_icon(project, export_dir)
  name = File.basename(LAYERED_ICON)
  if project.files.any? { |f| f.path == name }
    puts "add_targets: #{name} is already in the project"
    return
  end
  fail!("no #{LAYERED_ICON}") unless File.file?(File.join(LAYERED_ICON, "icon.json"))
  FileUtils.rm_rf(File.join(export_dir, name))
  FileUtils.cp_r(LAYERED_ICON, export_dir)
  ref = project.main_group.new_reference(name)
  # A folder Xcode treats as one file, as when it is dragged into a project.
  ref.last_known_file_type = "folder.iconcomposer.icon"
  ICON_TARGETS.each do |target_name|
    target = project.targets.find { |t| t.name == target_name } or fail!("no #{target_name} target for #{name}")
    target.add_resources([ref])
    target.build_configurations.each do |config|
      config.build_settings["ASSETCATALOG_COMPILER_APPICON_NAME"] = File.basename(name, ".icon")
    end
  end
  puts "add_targets: added #{name} to #{ICON_TARGETS.join(' and ')}"
end

export_dir = ARGV[0] or fail!("usage: ruby tools/ios/add_targets.rb <folder holding Xoria.xcodeproj>")
project_path = File.join(export_dir, "Xoria.xcodeproj")
fail!("no #{project_path}") unless File.directory?(project_path)

project = Xcodeproj::Project.open(project_path)
app = project.targets.find { |t| t.name == APP_TARGET } or fail!("no #{APP_TARGET} target in #{project_path}")
EXTENSIONS.each { |ext| add_extension(project, app, File.expand_path(export_dir), ext) }
add_layered_icon(project, File.expand_path(export_dir))
project.save
