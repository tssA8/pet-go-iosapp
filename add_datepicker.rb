#!/usr/bin/env ruby
# Add DatePickerStripView.swift to Xcode project

require 'xcodeproj'

project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)

# Find or create Playback group under snowballv2/UI
main_group = project.main_group
snowball_group = main_group.children.find { |g| g.path == 'snowballv2' }

unless snowball_group
  puts "❌ Cannot find snowballv2 group"
  exit 1
end

ui_group = snowball_group.children.find { |g| g.respond_to?(:path) && g.path == 'UI' }
unless ui_group
  puts "❌ Cannot find UI group"
  exit 1
end

playback_group = ui_group.children.find { |g| g.respond_to?(:path) && g.path == 'Playback' }
unless playback_group
  puts "❌ Playback group not found, listing UI children:"
  ui_group.children.each { |c| puts "  - #{c.path rescue c.name}" }
  exit 1
end

# Add file
file_path = '/Users/petertseng/Documents/snowballv2/snowballv2/UI/Playback/DatePickerStripView.swift'

# Check if already exists
existing = playback_group.files.find { |f| f.path.include?('DatePickerStripView') }
if existing
  puts "⚠️ DatePickerStripView already in project"
else
  file_ref = playback_group.new_file(file_path)
  
  # Add to target
  target = project.targets.find { |t| t.name == 'snowballv2' }
  target.source_build_phase.add_file_reference(file_ref)
  
  project.save
  puts "✅ Added DatePickerStripView.swift to Xcode project"
end
