require 'xcodeproj'

project_path = 'snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)

# Verify target
target = project.targets.first
puts "Target: #{target.name}"

# Find or create group path: snowballv2 -> Data -> Service
group = project.main_group['snowballv2']
if group.nil?
  puts "Error: 'snowballv2' group not found"
  exit 1
end

data_group = group['Data']
if data_group.nil?
  puts "Creating 'Data' group"
  data_group = group.new_group('Data')
end

service_group = data_group['Service']
if service_group.nil?
  puts "Creating 'Service' group"
  service_group = data_group.new_group('Service')
end

# Add file
file_name = 'VideoDownloader.swift'
file_path = "snowballv2/Data/Service/#{file_name}"

# Check if file exists in group
existing_file = service_group.files.find { |f| f.path == file_name }
if existing_file
  puts "File already exists in project: #{existing_file.path}"
else
  # Create file reference (relative to group's parent if needed, but usually relative to project root or group path)
  # Here we use new_file on the group, which handles path relative to group if group has path
  # Assuming physical structure matches group structure
  
  # Check if file needs to be added to target
  new_file_ref = service_group.new_file(file_name)
  target.add_file_references([new_file_ref])
  puts "Added #{file_name} to project and target"
end

project.save
