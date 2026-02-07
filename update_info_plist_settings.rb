
require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first

puts "Checking build settings for target: #{target.name}"

target.build_configurations.each do |config|
    generate = config.build_settings['GENERATE_INFOPLIST_FILE']
    puts "Configuration #{config.name}: GENERATE_INFOPLIST_FILE = #{generate}"
    
    if generate == 'YES'
        puts "  Adding NSPhotoLibraryAddUsageDescription..."
        config.build_settings['INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription'] = "Save video recordings to Photos"
        # Also NSPhotoLibraryUsageDescription just in case for older iOS or read access?
        # But we only need add-only. 
    end
end

project.save
puts "Project saved."
