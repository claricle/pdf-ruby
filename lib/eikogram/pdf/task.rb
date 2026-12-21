# frozen_string_literal: true

module Eikogram
  module Pdf
    module Task
      autoload :ExtractText, "eikogram/pdf/task/extract_text"
      autoload :ExtractImages, "eikogram/pdf/task/extract_images"
      autoload :FontInventory, "eikogram/pdf/task/font_inventory"
      autoload :PageResources, "eikogram/pdf/task/page_resources"
      autoload :ColorSpaceInventory, "eikogram/pdf/task/color_space_inventory"
      autoload :XObjectInventory, "eikogram/pdf/task/xobject_inventory"
      autoload :Merge, "eikogram/pdf/task/merge"
      autoload :Optimize, "eikogram/pdf/task/optimize"
      autoload :GenerateCorpus, "eikogram/pdf/task/generate_corpus"
      autoload :Benchmark, "eikogram/pdf/task/benchmark"
      autoload :MemoryProfile, "eikogram/pdf/task/memory_profile"
      autoload :RegenerateAppearances, "eikogram/pdf/task/regenerate_appearances"
      autoload :Thumbnail, "eikogram/pdf/task/thumbnail"
      autoload :VeraPdfCrossCheck, "eikogram/pdf/task/vera_pdf_cross_check"
    end
  end
end
