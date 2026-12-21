-- script to be run in modifier to unoffset dates
-- mvh 20261222
-- e.g. servercommand('modifier:patid,study,series,,0,lua/dateoffset.lua(-100)')
-- e.g servercommand('modifier:123456780,,,,0,lua/dateunoffset.lua(100)')

dateoffset = command_line or ''

local todo = false

  if Data.DeidentificationMethodCodeSequence then
    if Data.DeidentificationMethodCodeSequence[2] then
      if Data.DeidentificationMethodCodeSequence[2].CodeValue=='113107' then
	todo=true
      end
    end
  end

  if todo and dateoffset~='' then
    script('offset dates ' .. dateoffset);
    print("Offset dates by "..dateoffset.." days for "..Data.PatientID.." "..Data.SOPInstanceUID)
  end

  Data.DeidentificationMethodCodeSequence=nil
  Data.DeidentificationMethodCodeSequence={}
