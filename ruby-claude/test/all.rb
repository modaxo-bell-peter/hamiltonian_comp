# Run every test: ruby test/all.rb
Dir[File.join(__dir__, "*_test.rb")].each { require it }
