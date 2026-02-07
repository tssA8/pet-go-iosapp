
require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first
puts "NUCLEAR OPTION: Cleaning and rebuilding group structure for: #{target.name}"

# 1. Clear target build phase
target.source_build_phase.clear
puts "Cleared source build phase."

# 2. Find root group 'snowballv2'
root_group = project.main_group.find_subpath('snowballv2', true)

# 3. Clear all children of root group (files and subgroups)
# This removes all existing file references and subgroups under snowballv2
root_group.clear
root_group.path = 'snowballv2' # Ensure root path is correct
puts "Cleared root group 'snowballv2' and set path."

# 4. Rebuild structure
def add_files_from_dir(dir_path, group, target)
    # Add files in current dir
    Dir.glob(File.join(dir_path, '*.swift')).each do |file_path|
        file_name = File.basename(file_path)
        
        next if file_path.include?("snowballv2Tests") || file_path.include?("snowballv2UITests")

        # Create NEW file reference (we cleared everything so no duplicates)
        # Since group has path, file ref should be just filename
        file_ref = group.new_file(file_name) 
        
        target.add_file_references([file_ref])
        puts "  Added: #{file_name} to #{group.display_name}"
    end

    # Recurse into subdirectories
    Dir.glob(File.join(dir_path, '*/')).each do |subdir_path|
        subdir_name = File.basename(subdir_path)
        next if subdir_name == "Preview Content"
        next if subdir_name == "Assets.xcassets" 
        
        # Create NEW group with path
        subgroup = group.new_group(subdir_name, subdir_name)
        puts "  Created group: #{subdir_name}"
        
        add_files_from_dir(subdir_path, subgroup, target)
    end
end

root_source_dir = '/Users/petertseng/Documents/snowballv2/snowballv2'
add_files_from_dir(root_source_dir, root_group, target)

project.save
puts "Project saved (Nuclear rebuild complete)."
