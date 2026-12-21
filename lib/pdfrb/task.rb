# frozen_string_literal: true

module Pdfrb
  module Task
    autoload :ExtractText, "pdfrb/task/extract_text"
    autoload :ExtractImages, "pdfrb/task/extract_images"
    autoload :FontInventory, "pdfrb/task/font_inventory"
    autoload :PageResources, "pdfrb/task/page_resources"
    autoload :ColorSpaceInventory, "pdfrb/task/color_space_inventory"
    autoload :XObjectInventory, "pdfrb/task/xobject_inventory"
    autoload :Merge, "pdfrb/task/merge"
    autoload :Optimize, "pdfrb/task/optimize"
    autoload :GenerateCorpus, "pdfrb/task/generate_corpus"
    autoload :Benchmark, "pdfrb/task/benchmark"
    autoload :MemoryProfile, "pdfrb/task/memory_profile"
    autoload :RegenerateAppearances, "pdfrb/task/regenerate_appearances"
    autoload :Thumbnail, "pdfrb/task/thumbnail"
    autoload :VeraPdfCrossCheck, "pdfrb/task/vera_pdf_cross_check"
  end
end
