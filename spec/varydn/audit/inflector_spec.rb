RSpec.describe Varydn::Audit::Inflector do
  {
    "Patient" => %w[patients], "Person" => %w[people], "Category" => %w[categories], "Address" => %w[addresses],
    "Status" => %w[statuses], "Diagnosis" => %w[diagnoses], "Box" => %w[boxes], "Wife" => %w[wives],
    "Sheep" => %w[sheep], "Matrix" => %w[matrices], "Quiz" => %w[quizzes], "Octopus" => %w[octopi],
    "HTTPRequest" => %w[http_requests], "LabResult" => %w[lab_results],
    "Billing::Invoice" => %w[billing_invoices invoices], "Post::Comment" => %w[post_comments comments]
  }.each do |class_name, tables|
    it "guesses #{tables.join(" then ")} for #{class_name}" do
      expect(described_class.table_candidates(class_name)).to eq(tables)
    end
  end
end
