module Varydn
  module Audit
    class CLI
      # The operator's manual review notes for --notes, read while the options
      # are parsed so a bad file fails before anything is assessed or asked of
      # GitHub.
      module Notes
        LIMIT = 64 * 1024

        module_function

        def read(file)
          raise Error, "--notes #{file} is larger than #{LIMIT / 1024} KB" if File.size(file) > LIMIT

          notes = File.read(file, encoding: Encoding::UTF_8)
          raise Error, "--notes #{file} is not UTF-8 text" unless notes.valid_encoding?

          notes
        rescue SystemCallError => error
          raise Error, "--notes #{file} could not be read: #{error.message}"
        end
      end
    end
  end
end
