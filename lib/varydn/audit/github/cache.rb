require "digest"
require "fileutils"

module Varydn
  module Audit
    module Github
      # Responses on disk under the output directory, so a second run against
      # the same repository makes no requests. The directory is 0700 and each
      # file 0600: what branch protection allows and who reviewed what is not
      # for other accounts on the machine.
      #
      # Only answers that will not change on a retry are kept: successes, and
      # the 403 and 404 that mean "not readable with this token". `refresh`
      # ignores what is stored and overwrites it.
      class Cache
        DIRECTORY = ".varydn-audit/cache".freeze
        DIRECTORY_MODE = 0o700
        FILE_MODE = 0o600
        CACHEABLE = ->(response) { response.success? || [ 403, 404 ].include?(response.status) }

        def initialize(output_directory, refresh: false)
          @directory = Pathname(output_directory).expand_path.join(DIRECTORY)
          @refresh = refresh
        end

        def fetch(url)
          unless @refresh
            stored = read(url)
            return stored if stored
          end

          yield.tap { |response| write(url, response) if CACHEABLE.call(response) }
        end

        private

        def path_for(url)
          @directory.join("#{Digest::SHA256.hexdigest(url)}.json")
        end

        def read(url)
          path = path_for(url)
          # Read as UTF-8 whatever the locale: under LANG=C a review or commit
          # message with one accented letter would otherwise fail to parse.
          Response.from_json(path.read(encoding: Encoding::UTF_8)) if path.file?
        rescue JSON::ParserError, ArgumentError, KeyError
          nil
        end

        def write(url, response)
          prepare
          destination = path_for(url)
          staging = destination.sub_ext(".#{Process.pid}.tmp")
          File.open(staging, File::WRONLY | File::CREAT | File::TRUNC, FILE_MODE) { |file| file.write(response.to_json) }
          File.chmod(FILE_MODE, staging)
          File.rename(staging, destination)
        rescue SystemCallError => error
          raise Error, "could not write the GitHub cache in #{@directory}: #{error.message}"
        ensure
          FileUtils.rm_f(staging) if staging
        end

        # Both levels are tightened, including a directory left by an earlier
        # run with a looser umask.
        def prepare
          return if @prepared

          FileUtils.mkdir_p(@directory)
          [ @directory.dirname, @directory ].each { |directory| File.chmod(DIRECTORY_MODE, directory) }
          @prepared = true
        end
      end
    end
  end
end
