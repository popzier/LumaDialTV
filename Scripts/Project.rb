require "xcodeproj"
Dir.chdir(File.join(__dir__, ".."))
project = Xcodeproj::Project.new("LumaDialTV.xcodeproj")
project.root_object.attributes["LastUpgradeCheck"]="2700"
project.root_object.development_region = "zh-Hans"
project.root_object.known_regions = ["zh-Hans", "en", "Base"]
files = %w[App Core].flat_map do |dir|
  group = project.new_group(dir, dir)
  Dir["#{dir}/*.swift"].sort.map {|file| group.new_file(File.basename(file))}
end
resources = project.new_group("Resources","Resources")
resources.new_file("Info.plist")
wallpaper = resources.new_file("DesktopBackdrop.mov") if File.file?("Resources/DesktopBackdrop.mov")
if Dir.exist?("Resources/Snapshots")
  snapshots = resources.new_file("Snapshots")
  snapshots.last_known_file_type = "folder"
end
lists = %w[Resources/CCTV.m3u Resources/Satellite.m3u].select { |path| File.file?(path) }.map { |path| resources.new_file(File.basename(path)) }
[["LumaDialTV",:tvos,"17.0"], ["LumaDialMac",:osx,"14.0"]].each do |name,platform,version|
  tv = platform == :tvos
  target = project.new_target(:application,name,platform,version)
  target.add_file_references(files)
  target.resources_build_phase.add_file_reference(wallpaper) if wallpaper
  lists.each { |list| target.resources_build_phase.add_file_reference(list) }
  target.resources_build_phase.add_file_reference(snapshots) if snapshots
  target.resources_build_phase.add_file_reference(resources.new_file(tv ? "TV.xcassets" : "Mac.xcassets"))
  target.build_configurations.each do |cfg|
    settings = cfg.build_settings
    settings.delete("ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME")
    settings["SWIFT_VERSION"] = "5.0"
    settings["PRODUCT_NAME"] = name
    settings["MARKETING_VERSION"] = "1.0"
    settings["CURRENT_PROJECT_VERSION"] = "1"
    settings["PRODUCT_BUNDLE_IDENTIFIER"] = tv ? "org.example.lumadial.tv" : "org.example.lumadial.mac"
    settings["CODE_SIGN_STYLE"] = "Automatic"
    settings["INFOPLIST_FILE"] = "Resources/Info.plist"
    settings["ASSETCATALOG_COMPILER_APPICON_NAME"] = tv ? "TVIcon" : "AppIcon"
    settings["GENERATE_INFOPLIST_FILE"] = "NO"
    settings["SWIFT_EMIT_LOC_STRINGS"] = "NO"
    settings["LD_RUNPATH_SEARCH_PATHS"] = tv ? "$(inherited) @executable_path/Frameworks" : "$(inherited) @executable_path/../Frameworks"
    if tv
      settings["TARGETED_DEVICE_FAMILY"] = "3"
      settings["SUPPORTED_PLATFORMS"] = "appletvos appletvsimulator"
      settings["TVOS_DEPLOYMENT_TARGET"] = version
    else
      settings["MACOSX_DEPLOYMENT_TARGET"] = version
      settings["CODE_SIGN_IDENTITY"] = "-"
      settings["ENABLE_HARDENED_RUNTIME"] = "YES"
    end
  end
  scheme = Xcodeproj::XCScheme.new
  scheme.configure_with_targets(target,nil, launch_target: true)
  scheme.save_as(project.path,name,true)
end
project.save
