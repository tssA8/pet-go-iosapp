require 'xcodeproj'

project_path = 'snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)

target = project.targets.first
puts "Target: #{target.name}"

# Helper to find or create nested groups
def find_or_create_group(parent, name)
  group = parent[name]
  if group.nil?
    puts "Creating '#{name}' group"
    group = parent.new_group(name)
  end
  group
end

# Get main group
main_group = project.main_group['snowballv2']
if main_group.nil?
  puts "Error: 'snowballv2' group not found"
  exit 1
end

# Files to add with their group paths
files_to_add = [
  { path: 'Domain/Entity', file: 'TimelineBlock.swift' },
  { path: 'Domain/Entity', file: 'PlaybackMapping.swift' },
  { path: 'Data/Service', file: 'RequestThrottler.swift' },
  { path: 'UI/Playback', file: 'TimelineViewModel.swift' },
  { path: 'UI/Playback', file: 'TimelineView.swift' },
  { path: 'UI/Playback', file: 'TimelineScrollView.swift' }
]

files_to_add.each do |entry|
  parts = entry[:path].split('/')
  group = main_group
  
  parts.each do |part|
    group = find_or_create_group(group, part)
  end
  
  file_name = entry[:file]
  
  # Check if file already exists in group
  existing_file = group.files.find { |f| f.path == file_name }
  if existing_file
    puts "File already exists: #{entry[:path]}/#{file_name}"
  else
    new_file_ref = group.new_file(file_name)
    target.add_file_references([new_file_ref])
    puts "Added: #{entry[:path]}/#{file_name}"
  end
end

project.save
puts "Project saved successfully!"
