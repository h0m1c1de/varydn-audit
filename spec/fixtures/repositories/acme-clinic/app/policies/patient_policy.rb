class PatientPolicy < ApplicationPolicy
  def show? = user.clinician?
end
