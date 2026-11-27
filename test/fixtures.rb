require 'minitest'
require 'sketchup'
require 'tmpdir'
require 'fileutils'

# Builds the test models and texture with scriptup itself, once per test run.
module Fixtures
  MATERIALS = %w[Heather_Skin Heather_Shirt Heather_Hair Heather_Shoes Heather_Belt Heather_Socks Heather_Jacket
                 Heather_Gloves Heather_Hat Heather_Jeans].freeze
  DESCRIPTION = 'Heather is a software engineer at SketchUp.'.freeze
  GEO_REFERENCE = {
    'GeoReferenceNorthAngle' => 0.1557307335588798,
    'Latitude' => 40.018309,
    'LocationSource' => 'Manual',
    'Longitude' => -105.242139,
    'ModelTranslationX' => -18_871_519.616960514,
    'ModelTranslationY' => -174_402_260.58333763,
    'UsesGeoReferencing' => false
  }.freeze
  MODEL_DICTIONARIES = %w[GeoReference Survey Notes].freeze
  TEXTURE_SIZE = 1024
  SHIRT_COLOR = [48, 79, 73].freeze

  class << self
    attr_reader :dir, :heather_guid, :heather_persistent_id

    def generate
      @dir = Dir.mktmpdir('scriptup-fixtures')
      Minitest.after_run { FileUtils.remove_entry(@dir) }
      write_texture(File.join(@dir, 'texture_map.png'))
      write_heather(File.join(@dir, 'Heather.skp'))
      write_untitled(File.join(@dir, 'Untitled.skp'), File.join(@dir, 'Heather.skp'))
      @dir
    end

    private

    # A square RGBA gradient saved as PNG.
    def write_texture(path)
      pixels = Array.new(TEXTURE_SIZE * TEXTURE_SIZE) { |i| [i % 256, (i / TEXTURE_SIZE) % 256, 128, 255] }
      image = Sketchup::ImageRep.new
      image.set_data(TEXTURE_SIZE, TEXTURE_SIZE, 32, 0, pixels.flatten.pack('C*'))
      image.save_file(path)
    end

    def write_heather(path)
      Sketchup.file_new
      box(Sketchup.active_model.entities, 10)
      Sketchup.active_model.save(path)
    end

    def write_untitled(path, heather_path)
      Sketchup.file_new
      model = Sketchup.active_model
      MATERIALS.each { |name| model.materials.add(name) }
      model.materials['Heather_Shirt'].color = SHIRT_COLOR

      heather = model.definitions.load(heather_path) # loaded from file, so not internal
      heather.description = DESCRIPTION
      heather.attribute_dictionary('temp', true)['note'] = 'scratch'
      2.times { |i| model.entities.add_instance(heather, Geom::Transformation.translation([i * 20, 0, 0])) }

      group = model.entities.add_group
      box(group.entities, 3)

      MODEL_DICTIONARIES.each { |name| model.attribute_dictionary(name, true) }
      GEO_REFERENCE.each { |key, value| model.set_attribute('GeoReference', key, value) }
      %w[Survey Notes].each { |name| model.set_attribute(name, 'created_by', 'fixtures') }

      model.save(path)
      @heather_guid = heather.guid
      @heather_persistent_id = heather.persistent_id
    end

    def box(entities, size)
      entities.add_face([0, 0, 0], [size, 0, 0], [size, size, 0], [0, size, 0])
    end
  end
end
