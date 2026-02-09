require 'xcodeproj'
project_path = 'snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.find { |t| t.name == 'snowballv2' }

if target
  # Check if HomeKit is already linked
  existing = target.frameworks_build_phase.files.find { |f| f.file_ref && f.file_ref.name == 'HomeKit.framework' }
  
  if existing
    puts "HomeKit.framework already exists in target snowballv2"
  else
    # Add HomeKit framework
    # add_system_framework automatically handles the reference
    target.add_system_framework('HomeKit')
    project.save
    puts "Added HomeKit.framework to target snowballv2"
  end
else
  puts "Target snowballv2 not found"
end
