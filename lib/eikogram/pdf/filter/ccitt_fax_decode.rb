# frozen_string_literal: true

module Eikogram
  module Pdf
    module Filter
      module CCITTFaxDecode
        module_function

        def decoder(data, **_opts); data; end
        def encoder(data, **_opts); data; end
      end
    end
  end
end
