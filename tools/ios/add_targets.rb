# Adds Xoria's native extension targets to the Xcode project Godot exported
# for iPhone and iPad (issue #297).
#
# Godot writes one app target. Widgets (and later Live Activities) need an
# app extension beside it, which Godot can't make, so CI runs this right
# after the export:
#
#   ruby tools/ios/add_targets.rb build/ios
#
# For each extension under addons/xoria_native/ios/ (the widgets, the
# iMessage game) it copies the folder into the project, adds a target built from its Swift files, Info.plist and
# entitlements, and embeds the product in the app (Embed Foundation
# Extensions). The extension takes the app's team, version and build number,
# so the two always match as Apple requires.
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
    shared: ["native/XoriaKit/Sources/XoriaKit"],
    app_icon: "iMessage App Icon",
  },
].freeze

APP_TARGET = "Xoria"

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
    s["LD_RUNPATH_SEARCH_PATHS"] = ["$(inherited)", "@executable_path/Frameworks",
                                    "@executable_path/../../Frameworks"]
    # The same team, version and build number as the app.
    %w[DEVELOPMENT_TEAM MARKETING_VERSION CURRENT_PROJECT_VERSION CODE_SIGN_STYLE].each do |key|
      value = app_setting(app, key)
      s[key] = value if value
    end
  end

  # Built before the app, and copied into Xoria.app/PlugIns.
  app.add_dependency(target)
  embed = app.copy_files_build_phases.find { |p| p.name == "Embed Foundation Extensions" } ||
          app.new_copy_files_build_phase("Embed Foundation Extensions")
  embed.symbol_dst_subfolder_spec = :plug_ins
  embed.dst_path = ""
  file = embed.add_file_reference(target.product_reference, true)
  file.settings = { "ATTRIBUTES" => ["RemoveHeadersOnCopy"] }

  puts "add_targets: added #{ext[:name]} (#{ext[:bundle_id]}, iOS #{ext[:deployment_target]}+, #{swift.size} Swift files, #{catalogs.size} asset catalogs)"
end

export_dir = ARGV[0] or fail!("usage: ruby tools/ios/add_targets.rb <folder holding Xoria.xcodeproj>")
project_path = File.join(export_dir, "Xoria.xcodeproj")
fail!("no #{project_path}") unless File.directory?(project_path)

project = Xcodeproj::Project.open(project_path)
app = project.targets.find { |t| t.name == APP_TARGET } or fail!("no #{APP_TARGET} target in #{project_path}")
EXTENSIONS.each { |ext| add_extension(project, app, File.expand_path(export_dir), ext) }
project.save
