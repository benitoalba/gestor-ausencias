defmodule GestorAusencias.LocalDateTest do
  use ExUnit.Case, async: true

  alias GestorAusencias.LocalDate

  describe "from_utc/1" do
    test "in winter Spain is one hour ahead" do
      assert LocalDate.from_utc(~U[2027-01-15 22:59:59Z]) == ~D[2027-01-15]
      assert LocalDate.from_utc(~U[2027-01-15 23:00:00Z]) == ~D[2027-01-16]
    end

    test "in summer Spain is two hours ahead" do
      assert LocalDate.from_utc(~U[2027-06-30 21:59:59Z]) == ~D[2027-06-30]
      assert LocalDate.from_utc(~U[2027-06-30 22:00:00Z]) == ~D[2027-07-01]
    end

    test "summer time starts on the last Sunday of March and ends on that of October" do
      # 28 March 2027 and 31 October 2027.
      assert LocalDate.from_utc(~U[2027-03-27 22:30:00Z]) == ~D[2027-03-27]
      assert LocalDate.from_utc(~U[2027-03-28 22:30:00Z]) == ~D[2027-03-29]
      assert LocalDate.from_utc(~U[2027-10-30 22:30:00Z]) == ~D[2027-10-31]
      assert LocalDate.from_utc(~U[2027-10-31 22:30:00Z]) == ~D[2027-10-31]
    end

    test "New Year starts at 23:00 UTC" do
      assert LocalDate.from_utc(~U[2026-12-31 23:00:00Z]) == ~D[2027-01-01]
    end
  end
end
