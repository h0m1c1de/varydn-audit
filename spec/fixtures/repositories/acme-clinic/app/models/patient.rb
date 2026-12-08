class Patient < ApplicationRecord
  encrypts :ssn
end
