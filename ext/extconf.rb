require 'mkmf'
require 'fileutils'
require 'net/http'
require 'tmpdir'
require 'uri'

MAC = RUBY_PLATFORM =~ /darwin/
WIN = !MAC

extension_name = 'sketchup'
sdk_path = File.expand_path('../sketchup-sdk', __dir__)

# The SketchUp SDK isn't redistributable: the user supplies the zip from extensions.sketchup.com.
#   SKETCHUP_SDK_PATH  path to the SDK zip
#   SKETCHUP_SDK_URL   URL to download the zip from (SKETCHUP_SDK_TOKEN is sent as a bearer token)
def download(url, destination, token, limit = 10)
  abort 'Too many redirects while downloading the SketchUp SDK' if limit.zero?
  uri = URI(url)
  request = Net::HTTP::Get.new(uri)
  request['Authorization'] = "Bearer #{token}" if token && !token.empty?
  Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == 'https') do |http|
    http.request(request) do |response|
      case response
      when Net::HTTPSuccess then File.open(destination, 'wb') { |f| response.read_body { |chunk| f.write(chunk) } }
      when Net::HTTPRedirection then return download(response['location'], destination, nil, limit - 1)
      else abort "Failed to download the SketchUp SDK from #{url}: #{response.code} #{response.message}"
      end
    end
  end
end

def extract(zip, destination)
  FileUtils.mkdir_p(destination)
  # ditto keeps the framework's symlinks on macOS; Windows' bsdtar reads zips (MSYS's GNU tar doesn't).
  tar = File.join(ENV.fetch('SystemRoot', 'C:/Windows'), 'System32', 'tar.exe')
  ok = MAC ? system('ditto', '-x', '-k', '--noqtn', zip, destination) : system(tar, '-xf', zip, '-C', destination)
  abort "Failed to extract the SketchUp SDK from #{zip}" unless ok
end

unless File.directory?(sdk_path)
  zip = ENV['SKETCHUP_SDK_PATH']
  url = ENV['SKETCHUP_SDK_URL']
  if zip && !zip.empty?
    abort "SKETCHUP_SDK_PATH does not exist: #{zip}" unless File.file?(zip)
    extract(zip, sdk_path)
  elsif url && !url.empty?
    Dir.mktmpdir do |dir|
      download(url, File.join(dir, 'sdk.zip'), ENV['SKETCHUP_SDK_TOKEN'])
      extract(File.join(dir, 'sdk.zip'), sdk_path)
    end
  else
    abort <<~MESSAGE
      scriptup builds against the SketchUp C API SDK, which you have to provide.
      Download the #{MAC ? 'macOS' : 'Windows'} SDK from https://extensions.sketchup.com/sketchup-sdk and set
        SKETCHUP_SDK_PATH=/path/to/sdk.zip
      or
        SKETCHUP_SDK_URL=https://host/sdk.zip (optionally with SKETCHUP_SDK_TOKEN)
    MESSAGE
  end
end

# Work around for how framework headers are structured
if MAC && !File.exist?("#{sdk_path}/headers/SketchUpAPI")
  FileUtils.mkdir_p("#{sdk_path}/headers")
  FileUtils.symlink('../SketchUpAPI.framework/Headers', "#{sdk_path}/headers/SketchUpAPI")
end

# rubocop:disable Style/GlobalVars
$INCFLAGS << " -I#{sdk_path}/headers"
$CFLAGS << " #{'-Werror' if MAC } -O0 " if ENV['SCRIPTUP_DEVELOPMENT']

if MAC
  $DLDFLAGS.gsub!('-Wl,-multiply_defined,suppress', '')
  $DLDFLAGS << ' -Wl'
  $DLDFLAGS << " -F#{sdk_path} -framework SketchUpAPI"
  $DLDFLAGS << " -Wl,-rpath,#{sdk_path}"
else
  $DLDFLAGS << " -L#{sdk_path}/binaries/sketchup/x64 -lSketchUpAPI"
end
# rubocop:enable Style/GlobalVars

create_makefile(extension_name)
