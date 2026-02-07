
require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first
puts "Cleaning and restoring target: #{target.name}"

# 1. Clear existing build files
puts "Clearing #{target.source_build_phase.files_references.count} files from source build phase..."
target.source_build_phase.clear
puts "Cleared."

# 2. Add files back
def add_files_from_dir(dir_path, group, target)
    Dir.glob(File.join(dir_path, '*.swift')).each do |file_path|
        file_name = File.basename(file_path)
        
        # specific check to avoid adding tests to main target
        next if file_path.include?("snowballv2Tests") || file_path.include?("snowballv2UITests")

        # Find or create file reference
        # We prefer a reference that has a name?
        # group.files is array of PBXFileReference
        
        # Try to find existing reference in group
        file_ref = group.files.find { |f| f.path == file_name || f.name == file_name }
        
        unless file_ref
             file_ref = group.new_file(file_name)
             puts "  Created reference: #{file_name}"
        end
        
        # Add to target (since we cleared, we just add)
        # Check if already added in this pass? (target.source_build_phase.files_references is updated?)
        # Yes, standard Xcodeproj behavior.
        
        unless target.source_build_phase.files_references.include?(file_ref)
            target.add_file_references([file_ref])
            puts "  Added: #{file_name}"
        else
            puts "  Skipping duplicate add attempt for: #{file_name}" 
        end
    end

    # Recurse into subdirectories
    Dir.glob(File.join(dir_path, '*/')).each do |subdir_path|
        subdir_name = File.basename(subdir_path)
        next if subdir_name == "Preview Content"
        next if subdir_name == "Assets.xcassets" 
        
        # Find or create subgroup
        subgroup = group.find_subpath(subdir_name, true)
        
        add_files_from_dir(subdir_path, subgroup, target)
    end
end

root_source_dir = '/Users/petertseng/Documents/snowballv2/snowballv2'
root_group = project.main_group.find_subpath('snowballv2', true)

if root_group
    add_files_from_dir(root_source_dir, root_group, target)
    project.save
    puts "Project saved."
else
    puts "Error: Could not find root group 'snowballv2'"
end
