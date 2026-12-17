defmodule GestorAusencias.TimeOff.WorkingDaysTest do
  use ExUnit.Case, async: true

  alias GestorAusencias.TimeOff.WorkingDays

  doctest WorkingDays

  # A fixed calendar, so these tests don't depend on config/config.exs.
  @holidays %{
    ~D[2027-01-01] => "Año Nuevo",
    ~D[2027-01-06] => "Epifanía del Señor",
    ~D[2027-03-26] => "Viernes Santo"
  }

  describe "weekend?/1" do
    test "is true on Saturday and Sunday only" do
      assert WorkingDays.weekend?(~D[2027-01-09])
      assert WorkingDays.weekend?(~D[2027-01-10])
      refute WorkingDays.weekend?(~D[2027-01-08])
      refute WorkingDays.weekend?(~D[2027-01-11])
    end
  end

  describe "working_day?/2" do
    test "excludes weekends and holidays" do
      assert WorkingDays.working_day?(~D[2027-01-05], @holidays)
      refute WorkingDays.working_day?(~D[2027-01-06], @holidays)
      refute WorkingDays.working_day?(~D[2027-01-09], @holidays)
    end
  end

  describe "count/3" do
    test "a full Monday-to-Friday week is 5 days" do
      assert WorkingDays.count(~D[2027-02-01], ~D[2027-02-05], @holidays) == 5
    end

    test "both ends are included" do
      assert WorkingDays.count(~D[2027-02-03], ~D[2027-02-03], @holidays) == 1
    end

    test "skips the weekend in the middle of a range" do
      # Thursday 4 to Tuesday 9 February: Thu, Fri, Mon, Tue
      assert WorkingDays.count(~D[2027-02-04], ~D[2027-02-09], @holidays) == 4
    end

    test "skips holidays" do
      # Monday 4 to Friday 8 January 2027, with Epiphany on Wednesday
      assert WorkingDays.count(~D[2027-01-04], ~D[2027-01-08], @holidays) == 4
    end

    test "a weekend-only range has no working days" do
      assert WorkingDays.count(~D[2027-02-06], ~D[2027-02-07], @holidays) == 0
    end

    test "a holiday on its own has no working days" do
      assert WorkingDays.count(~D[2027-03-26], ~D[2027-03-26], @holidays) == 0
    end

    test "returns 0 when the range is backwards" do
      assert WorkingDays.count(~D[2027-02-05], ~D[2027-02-01], @holidays) == 0
    end

    test "uses the configured national holidays by default" do
      # Monday 22 to Friday 26 March 2027; 26 March is Good Friday.
      assert WorkingDays.count(~D[2027-03-22], ~D[2027-03-26]) == 4
    end
  end

  describe "next_working_day/2" do
    test "returns the same date on a working day" do
      assert WorkingDays.next_working_day(~D[2027-01-05], @holidays) == ~D[2027-01-05]
    end

    test "jumps over holidays and weekends" do
      # Friday 1 January (holiday) -> Monday 4 January
      assert WorkingDays.next_working_day(~D[2027-01-01], @holidays) == ~D[2027-01-04]
    end
  end
end
