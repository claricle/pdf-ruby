# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # URI dict (s12.5.6.5). Catalog /URI dict for base URI and
        # retriever map.
        class URIDict < Eikogram::Pdf::Model::Cos::Dictionary
          arlington_object "URI"
          def base; self[:Base]; end
          def retriever_map; self[:Map]; end

          def has_base?
            !!base
          end
        end
      end
    end
  end
end
