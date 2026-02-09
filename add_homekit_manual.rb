require 'xcodeproj'
project_path = 'snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.find { |t| t.name == 'snowballv2' }

if target
  # Find or create Frameworks group
  frameworks_group = project.main_group.find_subpath('Frameworks', true)
  
  # Check if reference already exists in group
  ref = frameworks_group.files.find { |f| f.path == 'System/Library/Frameworks/HomeKit.framework' }
  
  unless ref
    # Create new file reference relative to SDKROOT
    ref = frameworks_group.new_file('System/Library/Frameworks/HomeKit.framework')
    ref.source_tree = 'SDKROOT'
    puts "Created file reference for HomeKit.framework"
  end
  
  # Check if added to build phase
  unless target.frameworks_build_phase.files.any? { |f| f.file_ref && f.file_ref.path == ref.path }
    target.frameworks_build_phase.add_file_reference(ref)
    puts "Added HomeKit.framework to build phase"
    project.save
    puts "Project saved."
  else
    puts "HomeKit.framework already linked in build phase"
  end
else
  puts "Target snowballv2 not found"
end
