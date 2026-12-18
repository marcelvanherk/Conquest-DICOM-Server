#ifndef	_NKIQRSOP_H_
#	define	_NKIQRSOP_H_

/*
19990317	ljz	NKI-specific code
20001128	ljz	Fix: Crashes happened when more than one 'ServerChildThread' was
			active. m_pDCO was wrongly shared by all threads !!
20010429        mvh     Added GETADDO to allow optional read ahead withing calling program
20010502        mvh     Added extrabytes pointer to Read and RetrieveOn
20020415        mvh     ProcessDDO now returns status (to allow compression error check)
20020613	ljz	Added prototypes for DecompressNKI and CompressNKI
20021115	mvh	Added Generic retrieve classes
20030522	ljz	Added prototype of ComputeCRC
20030701        mvh     QualifyOn now also has compression parameter
20030702        mvh     added ExtendedPDU_Service
20030704        mvh     Changed ProcessDDO parameter to **DDO (for recompress)
20050118	mvh	replaced thread local storage under linux with variables in object
20050121	mvh	Changed filename to lower case
20050211	mvh	Removed need for thread local storage
20090209	mvh	Added QueryMoveScript callback
20091231	bcb	Added HAVE_LIBJPEG (version 6c!) and HAVE_JASPER for external library support (beta for now)
			Changed char* to const char* and cast time_t as int for gcc4.2 warnings
20100111	mvh	Merged
20100703	mvh	Merged some bcb OpenJPG changes
20100706	bcb	Added support for J2K and Jasper
20100721	mvh	Merged
20110118	mvh	Derived ExtendedPDU_Service from CheckedPDU_Service
20110118	mvh	Added lua_State to ExtendedPDU_Service
20110119	mvh	Added *VariableVRs and ThreadNum to ExtendedPDU_Service
20110122	mvh	Added ExtendedPDU_Service destructor
20160219	mvh	Removed jasper and openjpeg stuff here
20180315	mvh	Started on C-GET
20181222	mvh	Added WriteGet for C-GET client; results in image information in ADDO
20200203	mvh	Added LUA51EXTERN option for dynamic loading of lua5.1.dll
20240617	mvh	Add PDUSize to ExtendedPDU_Service for testing
20260908	mvh	SM1312+Claude caught that ExtendedPDU_Service CompressionTypes were uninitialized, now set to ""
20261007	mvh	Implement AllowOnlyMappedLocalAE and AllowOnlyMappedRemoteAE
20261008	mvh	Fix above for passed *A having spaces after the AE
20261010	mvh	Call now with IP passed and *A without spaces
20261010	mvh	Added CheckIPofRemoteAE; for now only works for numeric IP4 address in acrnema.map
20261218	mvh	Added allowscript parameter to all RETRIEVE/GET Read functions (mmd U1)
*/

#ifdef LUA51EXTERN
extern "C" {
#include "lua_dyn.h"
extern lua_All_functions LuaFunctions;
}
#else
#include "lua.hpp"
#endif

extern	Array < ACRNemaAddress * > ACRNemaAddressArray;
	
class	ExtendedPDU_Service	:
	public		CheckedPDU_Service
	{
		BOOL	AddTransferSyntaxs(PresentationContext &);	// override original function
		char	RequestedCompressionType[64];
		char	AcceptedCompressionType[64];
	public:
		BOOL	SetRequestedCompressionType(const char *type);
		char*	GetAcceptedCompressionType(UID uid);
		ExtendedPDU_Service (char *filename = NULL) : CheckedPDU_Service(filename) 
		{ L = NULL;
		  memset(VariableVRs, 0, sizeof(VariableVRs));
		  ThreadNum = 0;
		  RequestedCompressionType[0] = 0;
		  AcceptedCompressionType[0]  = 0;
		  
               	  char	szRootSC[64];
               	  char	szTemp[32];
                  if (!MyGetPrivateProfileString(RootConfig, "MicroPACS", RootConfig,
               			szRootSC, 64, ConfigFile)) return;
               	  if (!MyGetPrivateProfileString(szRootSC, "PDUSize", "",
               			szTemp, 32, ConfigFile)) return;
               	  if (szTemp[0]) pdusize = atoi(szTemp);
		};

		BOOL	ShouldIAcceptLocalMapped(BYTE	*A, int ip)
		{ char	szRootSC[64];
               	  char	szTemp[32];
                  if (!MyGetPrivateProfileString(RootConfig, "MicroPACS", RootConfig,
               			szRootSC, 64, ConfigFile)) return FALSE;
               	  if (!MyGetPrivateProfileString(szRootSC, "AllowOnlyMappedLocalAE", "0",
               			szTemp, 32, ConfigFile)) return TRUE;
		  if (atoi(szTemp)==0) return TRUE;
		  int Index=0;
		  while ( Index < ACRNemaAddressArray.GetSize() )
                  { ACRNemaAddress *AAPtr = ACRNemaAddressArray.Get(Index);
                    if (strchr(AAPtr->IP, '*')==NULL) 
		    { if (strcmp(AAPtr->IP, "127.0.0.1")==0 || strcmp(AAPtr->IP, "localhost")==0)
			if (atoi(AAPtr->Port)==atoi((char *)Port))
			  if (strcmp((char *)A, AAPtr->Name)==0) return TRUE;
		    }
                    ++Index;
		  };
		  return FALSE;
		};

		BOOL	ShouldIAcceptRemoteMapped(BYTE	*A, int ip)
		{ char	szRootSC[64];
               	  char	szTemp[32];
                  if (!MyGetPrivateProfileString(RootConfig, "MicroPACS", RootConfig,
               			szRootSC, 64, ConfigFile)) return FALSE;
               	  if (!MyGetPrivateProfileString(szRootSC, "CheckIPofRemoteAE", "0",
               			szTemp, 32, ConfigFile)) return FALSE;
		  int CheckIP = atoi(szTemp);
               	  if (!MyGetPrivateProfileString(szRootSC, "AllowOnlyMappedRemoteAE", "0",
               			szTemp, 32, ConfigFile)) return TRUE;
		  if (atoi(szTemp)==0) return TRUE;
		  int Index=0;
		  while ( Index < ACRNemaAddressArray.GetSize() )
                  { ACRNemaAddress *AAPtr = ACRNemaAddressArray.Get(Index);
                    if (strchr(AAPtr->IP, '*')==NULL) 
		    { if (strcmp((char *)A, AAPtr->Name)==0) 
		      { if (CheckIP)
			{ char addr[32];
		          sprintf(addr, "%d.%d.%d.%d", ip&255, (ip>>8)&255, (ip>>16)&255, (ip>>24)&255);
			  if (strcmp(addr, AAPtr->IP)!=0) return FALSE;
			}
	                return TRUE;
		      }
		    }
                    ++Index;
		  };
		  return FALSE;
		};

		~ExtendedPDU_Service () 
		{ if (L) lua_close(L);
		  if (VariableVRs[0]) delete VariableVRs[0];
		  if (VariableVRs[1]) delete VariableVRs[1];
		  if (VariableVRs[2]) delete VariableVRs[2];
		};

		// scripting state per association
		lua_State *L;
		VR *VariableVRs[3];
		int ThreadNum;
	};

class	StandardRetrieveNKI	:
	public	CMoveRQ,
	public	CMoveRSP,
	public	CGetRQ,
	public	CGetRSP
	{
	public:
		StandardRetrieveNKI();
		virtual	BOOL	GetUID (UID	&uid) { return (uGetUID(uid)); };
		virtual	BOOL	uGetUID ( UID &) = 0;
		virtual	BOOL	QueryMoveScript (PDU_Service *PDU, DICOMCommandObject *DCO, DICOMDataObject *DDO) = 0;
		virtual	BOOL	SearchOn ( DICOMDataObject	*,
					Array < DICOMDataObject *> *) = 0;
		virtual	BOOL	RetrieveOn (	DICOMDataObject *,
						DICOMDataObject **,
						StandardStorage	**,
						DICOMCommandObject	   *,
					        Array < DICOMDataObject *> *,
						void *) = 0;
		virtual	BOOL	QualifyOn ( BYTE *, BYTE *, BYTE *, BYTE *, BYTE * ) = 0;
		virtual	BOOL	CallBack (	DICOMCommandObject	*,
						DICOMDataObject	* ) = 0;
		BOOL	Read (	ExtendedPDU_Service *, DICOMCommandObject *, void *ExtraBytes, BOOL cget, BOOL allowscript );
		BOOL	Write ( PDU_Service	*, DICOMDataObject	*, BYTE	*);
		BOOL	WriteGet ( PDU_Service	*, DICOMDataObject	*, Array < DICOMDataObject *> *);
	};


class	PatientRootRetrieveNKI	:
			public	StandardRetrieveNKI
	{
	public:
		BOOL	GetUID ( UID & );
		BOOL	uGetUID ( UID &uid ) { return ( GetUID(uid) ); };

		inline	BOOL	Read (	ExtendedPDU_Service	*PDU,
					DICOMCommandObject	*DCO,
					void 			*ExtraBytes,
					BOOL allowscript  )
			{ return ( StandardRetrieveNKI :: Read ( PDU, DCO, ExtraBytes, FALSE, allowscript ) ); };

		BOOL	Write (	PDU_Service	*PDU,
						DICOMDataObject	*DDO,
						BYTE	*ACRNema)
			{ return ( StandardRetrieveNKI :: Write ( PDU,
						DDO, ACRNema )); };
	};


class	StudyRootRetrieveNKI	:
			public	StandardRetrieveNKI
	{
	public:
		BOOL	GetUID ( UID & );
		BOOL	uGetUID ( UID &uid ) { return ( GetUID(uid) ); };
		
		inline	BOOL	Read (	ExtendedPDU_Service	*PDU,
					DICOMCommandObject	*DCO,
					void 			*ExtraBytes,
					BOOL allowscript  )
			{ return ( StandardRetrieveNKI :: Read ( PDU, DCO, ExtraBytes, FALSE, allowscript ) ); };

		BOOL	Write (	PDU_Service	*PDU,
						DICOMDataObject	*DDO,
						BYTE	*ACRNema)
			{ return ( StandardRetrieveNKI :: Write ( PDU,
						DDO, ACRNema )); };
	};


class	PatientStudyOnlyRetrieveNKI	:
			public	StandardRetrieveNKI
	{
	public:
		BOOL	GetUID ( UID & );
		BOOL	uGetUID ( UID &uid ) { return ( GetUID(uid) ); };
		
		inline	BOOL	Read (	ExtendedPDU_Service	*PDU,
					DICOMCommandObject	*DCO,
					void 			*ExtraBytes,
					BOOL allowscript  )
			{ return ( StandardRetrieveNKI :: Read ( PDU, DCO, ExtraBytes, FALSE, allowscript ) ); };

		BOOL	Write (	PDU_Service	*PDU,
						DICOMDataObject	*DDO,
						BYTE	*ACRNema)
			{ return ( StandardRetrieveNKI :: Write ( PDU,
						DDO, ACRNema )); };
	};
						

class	PatientRootRetrieveGeneric	:
			public	StandardRetrieveNKI
	{
	public:
		BOOL	GetUID ( UID & );
		BOOL	uGetUID ( UID &uid ) { return ( GetUID(uid) ); };

		inline	BOOL	Read (	ExtendedPDU_Service	*PDU,
					DICOMCommandObject	*DCO,
					void 			*ExtraBytes,
					BOOL allowscript  )
			{ return ( StandardRetrieveNKI :: Read ( PDU, DCO, ExtraBytes, FALSE, allowscript ) ); };

		BOOL	Write (	PDU_Service	*PDU,
						DICOMDataObject	*DDO,
						BYTE	*ACRNema)
			{ return ( StandardRetrieveNKI :: Write ( PDU,
						DDO, ACRNema )); };
	};


class	StudyRootRetrieveGeneric	:
			public	StandardRetrieveNKI
	{
	public:
		BOOL	GetUID ( UID & );
		BOOL	uGetUID ( UID &uid ) { return ( GetUID(uid) ); };
		
		inline	BOOL	Read (	ExtendedPDU_Service	*PDU,
					DICOMCommandObject	*DCO,
					void 			*ExtraBytes,
					BOOL allowscript  )
			{ return ( StandardRetrieveNKI :: Read ( PDU, DCO, ExtraBytes, FALSE, allowscript ) ); };

		BOOL	Write (	PDU_Service	*PDU,
						DICOMDataObject	*DDO,
						BYTE	*ACRNema)
			{ return ( StandardRetrieveNKI :: Write ( PDU,
						DDO, ACRNema )); };
	};


class	PatientStudyOnlyRetrieveGeneric	:
			public	StandardRetrieveNKI
	{
	public:
		BOOL	GetUID ( UID & );
		BOOL	uGetUID ( UID &uid ) { return ( GetUID(uid) ); };
		
		inline	BOOL	Read (	ExtendedPDU_Service	*PDU,
					DICOMCommandObject	*DCO,
					void 			*ExtraBytes,
					BOOL allowscript  )
			{ return ( StandardRetrieveNKI :: Read ( PDU, DCO, ExtraBytes, FALSE, allowscript ) ); };

		BOOL	Write (	PDU_Service	*PDU,
						DICOMDataObject	*DDO,
						BYTE	*ACRNema)
			{ return ( StandardRetrieveNKI :: Write ( PDU,
						DDO, ACRNema )); };
	};

class	PatientRootGetGeneric	:
			public	StandardRetrieveNKI
	{
	public:
		BOOL	GetUID ( UID & );
		BOOL	uGetUID ( UID &uid ) { return ( GetUID(uid) ); };

		inline	BOOL	Read (	ExtendedPDU_Service	*PDU,
					DICOMCommandObject	*DCO,
					void 			*ExtraBytes,
					BOOL allowscript  )
			{ return ( StandardRetrieveNKI :: Read ( PDU, DCO, ExtraBytes, TRUE, allowscript ) ); };

		BOOL	Write (	PDU_Service	*PDU,
						DICOMDataObject	*DDO,
						BYTE	*ACRNema)
			{ return ( StandardRetrieveNKI :: Write ( PDU,
						DDO, ACRNema)); };
	};


class	StudyRootGetGeneric	:
			public	StandardRetrieveNKI
	{
	public:
		BOOL	GetUID ( UID & );
		BOOL	uGetUID ( UID &uid ) { return ( GetUID(uid) ); };
		
		inline	BOOL	Read (	ExtendedPDU_Service	*PDU,
					DICOMCommandObject	*DCO,
					void 			*ExtraBytes,
					BOOL allowscript  )
			{ return ( StandardRetrieveNKI :: Read ( PDU, DCO, ExtraBytes, TRUE, allowscript ) ); };

		BOOL	Write (	PDU_Service	*PDU,
						DICOMDataObject	*DDO,
						BYTE	*ACRNema)
			{ return ( StandardRetrieveNKI :: Write ( PDU,
						DDO, ACRNema)); };
	};


class	PatientStudyOnlyGetGeneric	:
			public	StandardRetrieveNKI
	{
	public:
		BOOL	GetUID ( UID & );
		BOOL	uGetUID ( UID &uid ) { return ( GetUID(uid) ); };
		
		inline	BOOL	Read (	ExtendedPDU_Service	*PDU,
					DICOMCommandObject	*DCO,
					void 			*ExtraBytes,
					BOOL allowscript  )
			{ return ( StandardRetrieveNKI :: Read ( PDU, DCO, ExtraBytes, TRUE, allowscript ) ); };

		BOOL	Write (	PDU_Service	*PDU,
						DICOMDataObject	*DDO,
						BYTE	*ACRNema)
			{ return ( StandardRetrieveNKI :: Write ( PDU,
						DDO, ACRNema)); };
	};

BOOL ProcessDDO(DICOMDataObject** pDDO, DICOMCommandObject* pDCO, ExtendedPDU_Service *PDU);
BOOL DecompressNKI(DICOMDataObject* pDDO);
BOOL CompressNKI(DICOMDataObject* pDDO, int iCompressMode = 2);

#ifdef HAVE_J2K // JPEG 2000 stuff
extern	int	DebugLevel;
#endif //End HAVE_J2K

unsigned int ComputeCRC(char* pcData, int iNbChars);
BOOL recompress(DICOMDataObject **pDDO, const char *Compression, const char *Filename, BOOL StripGroup2, ExtendedPDU_Service *PDU);
BOOL recompressFile(char *File, char *Compression, ExtendedPDU_Service *PDU);

#endif
