
require 'xcodeproj'
project_path = '/Users/petertseng/Documents/snowballv2/snowballv2.xcodeproj'
project = Xcodeproj::Project.open(project_path)
target = project.targets.first

files_to_check = [
  'RoomRepository.swift',
  'RoomEntity.swift',
  'HomeKitService.swift',
  'HomeKitServiceProtocol.swift', # Protocol defined in HomeKitService.swift?
  'RoomRepositoryProtocol.swift' # Protocol defined in RoomRepositoryProtocol.swift?
]

puts "Checking file membership in target: #{target.name}"

files_found = 0
target.source_build_phase.files_references.each do |file_ref|
    next unless file_ref
    if files_to_check.include?(file_ref.name)
        puts "  Found: #{file_ref.name}"
        files_found += 1
    end
end

puts "Found #{files_found} out of #{files_to_check.count} files."
