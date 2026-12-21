-- script to be run in modifier to offset dates
-- mvh 20261216
-- e.g. servercommand('modifier:patid,study,series,,0,lua/dateoffset.lua(-100)')
-- e.g servercommand('modifier:123456780,,,,0,lua/dateoffset.lua(-100)')

dateoffset = command_line or ''

  if Data.DeidentificationMethodCodeSequence then
    if Data.DeidentificationMethodCodeSequence[2] then
      if Data.DeidentificationMethodCodeSequence[2].CodeValue=='113107' then
	print('Date offset already applied for '..Data.PatientID..' '..Data.SOPInstanceUID)
	return
      end
    end
  end

  if dateoffset~='' then
    script('offset dates ' .. dateoffset);
    print("Offset dates by "..dateoffset.." days for "..Data.PatientID.." "..Data.SOPInstanceUID)
  end

  Data.DeidentificationMethodCodeSequence=nil
  Data.DeidentificationMethodCodeSequence={}
  local n=0
  Data.DeidentificationMethodCodeSequence[n].CodeValue = '113100'
  Data.DeidentificationMethodCodeSequence[n].CodingSchemeDesignator = 'DCM'
  Data.DeidentificationMethodCodeSequence[n].CodeMeaning = 'Basic Application Confidentiality Profile'
  n=n+1
  Data.DeidentificationMethodCodeSequence[n].CodeValue = '113105'
  Data.DeidentificationMethodCodeSequence[n].CodingSchemeDesignator = 'DCM'
  Data.DeidentificationMethodCodeSequence[n].CodeMeaning = 'Clean Descriptors Option'
  n=n+1
  if dateoffset~='' then
    Data.DeidentificationMethodCodeSequence[n].CodeValue = '113107'
    Data.DeidentificationMethodCodeSequence[n].CodingSchemeDesignator = 'DCM'
    Data.DeidentificationMethodCodeSequence[n].CodeMeaning = 'Retain Longitudinal Temporal Information Modified Dates Option'
    n=n+1
    Data.LongitudinalTemporalInformationModified = 'MODIFIED'
  else
    Data.DeidentificationMethodCodeSequence[n].CodeValue = '113106'
    Data.DeidentificationMethodCodeSequence[n].CodingSchemeDesignator = 'DCM'
    Data.DeidentificationMethodCodeSequence[n].CodeMeaning = 'Retain Longitudinal Temporal Information'
    n=n+1
    Data.LongitudinalTemporalInformationModified = 'UNMODIFIED'
  end
  Data.DeidentificationMethodCodeSequence[n].CodeValue = '113109'
  Data.DeidentificationMethodCodeSequence[n].CodingSchemeDesignator = 'DCM'
  Data.DeidentificationMethodCodeSequence[n].CodeMeaning = 'Retain Device Identity Option'
