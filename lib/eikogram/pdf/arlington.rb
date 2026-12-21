# frozen_string_literal: true

module Eikogram
  module Pdf
    # Arlington PDF Model integration layer. Loads the vendored TSVs
    # from `data/eikogram/pdf/arlington/<version>/*.tsv` and surfaces them as
    # typed records (`ObjectDefinition` -> `FieldDefinition`).
    #
    # Drives the field metadata on every `Model::Type::*` class via
    # `Dictionary.arlington_object "Name"`. Predicates (`fn:...`) are
    # lexed/parsed/evaluated on demand by the predicate sub-namespace.
    module Arlington
      autoload :Type, "eikogram/pdf/arlington/type"
      autoload :PdfVersion, "eikogram/pdf/arlington/pdf_version"
      autoload :Loader, "eikogram/pdf/arlington/loader"
      autoload :ObjectDefinition, "eikogram/pdf/arlington/object_definition"
      autoload :FieldDefinition, "eikogram/pdf/arlington/field_definition"
      autoload :Predicate, "eikogram/pdf/arlington/predicate"
    end
  end
end
