# Uncomment the next line to define a global platform for your project
platform :ios, '15.0'

target 'snowballv2' do
  use_frameworks!

  # FFmpeg Kit for RTSP recording (community-maintained version)
  # Original arthenica/ffmpeg-kit was retired, using luthviar's fork
  pod 'ffmpeg-kit-ios-full', :git => 'https://github.com/luthviar/ffmpeg-kit-ios-full.git'

end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
    end
  end
end
