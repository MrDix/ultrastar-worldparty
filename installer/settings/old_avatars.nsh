; ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~
; UltraStar WorldParty: Player pictures of older versions
; ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~

; Up to version 24.09 the game had 56 player pictures. Only these files are
; removed, never other pictures in the folder: they belong to the user. A file
; is only removed if its name, size and MD5 are those of an old picture. If one
; of the calls fails, the file stays. It is open from the check to the removal,
; so nothing can replace it in between. The game does not show the old pictures
; anyway. The list is checked by tests/check_old_avatars.py

!macro RemoveOldAvatarFunction UN
  Function ${UN}RemoveOldAvatar
    Exch $R2 ; MD5
    Exch
    Exch $R1 ; size
    Exch 2
    Exch $R0 ; name
    Push $0  ; provider
    Push $1  ; buffer
    Push $2  ; number of bytes, then address and value of a byte
    Push $3  ; result of a call, then position
    Push $4  ; hash
    Push $5  ; MD5 of the file
    Push $6  ; file

    StrCpy $R0 "$INSTDIR\avatars\$R0"
    StrCpy $5 ""
    ${If} ${FileExists} "$R0"
      System::Alloc 65536 ; all old pictures are smaller
      Pop $1
      StrCpy $2 0
      ; GENERIC_READ and DELETE, FILE_SHARE_READ, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT
      System::Call 'kernel32::CreateFile(t R0, i 0x80010000, i 1, i 0, i 3, i 0x200000, i 0) i.r6'
      ${If} $6 <> -1
        System::Call 'kernel32::ReadFile(i r6, i r1, i 65536, *i .r2, i 0) i.r3'
        ${If} $3 = 0
          StrCpy $2 0
        ${EndIf}
      ${EndIf}
      ${If} $2 = $R1
        ; PROV_RSA_FULL, CRYPT_VERIFYCONTEXT, CALG_MD5, HP_HASHVAL
        System::Call 'advapi32::CryptAcquireContext(*i .r0, i 0, i 0, i 1, i 0xF0000000) i.r3'
        ${If} $3 <> 0
          System::Call 'advapi32::CryptCreateHash(i r0, i 0x8003, i 0, i 0, *i .r4) i.r3'
          ${If} $3 <> 0
            System::Call 'advapi32::CryptHashData(i r4, i r1, i r2, i 0) i.r3'
            ${If} $3 <> 0
              System::Call 'advapi32::CryptGetHashParam(i r4, i 2, i r1, *i 16, i 0) i.r3'
              ${If} $3 <> 0
                ${For} $3 0 15
                  IntOp $2 $1 + $3
                  System::Call '*$2(&i1 .r2)'
                  IntOp $2 $2 & 0xFF
                  IntFmt $2 "%02x" $2
                  StrCpy $5 "$5$2"
                ${Next}
              ${EndIf}
            ${EndIf}
            System::Call 'advapi32::CryptDestroyHash(i r4)'
          ${EndIf}
          System::Call 'advapi32::CryptReleaseContext(i r0, i 0)'
        ${EndIf}
      ${EndIf}
      ${If} $5 == $R2
        ; FileDispositionInfo with DeleteFile = 1: this file is removed when it is closed
        System::Call '*$1(&i1 1)'
        System::Call 'kernel32::SetFileInformationByHandle(i r6, i 4, i r1, i 1)'
      ${EndIf}
      ${If} $6 <> -1
        System::Call 'kernel32::CloseHandle(i r6)'
      ${EndIf}
      System::Free $1
    ${EndIf}

    Pop $6
    Pop $5
    Pop $4
    Pop $3
    Pop $2
    Pop $1
    Pop $0
    Pop $R0
    Pop $R2
    Pop $R1
  FunctionEnd
!macroend

!insertmacro RemoveOldAvatarFunction ""
!insertmacro RemoveOldAvatarFunction "un."

!macro RemoveOldAvatar UN Name Size MD5
  Push "${Name}"
  Push "${Size}"
  Push "${MD5}"
  Call ${UN}RemoveOldAvatar
!macroend

; UN is "un." in the uninstaller, otherwise empty
!macro RemoveOldAvatars UN
  !insertmacro RemoveOldAvatar "${UN}" "boy11.jpg" 34342 a2eaa67f6dd35a3d6f2024592145cad0
  !insertmacro RemoveOldAvatar "${UN}" "boy12.jpg" 36251 2dfe351c88a221a99710f67b69b399fc
  !insertmacro RemoveOldAvatar "${UN}" "boy13.jpg" 37758 0ff5d2545d7b9c7c8f661622c28fef15
  !insertmacro RemoveOldAvatar "${UN}" "boy14.jpg" 34335 7d42cb24dd97826d523031523d3dec88
  !insertmacro RemoveOldAvatar "${UN}" "boy15.jpg" 31866 c93e8b97b4f1836b6df41b124dd7b3f7
  !insertmacro RemoveOldAvatar "${UN}" "boy16.jpg" 33701 d41d6d2bd9350a8be132f8a0874f7add
  !insertmacro RemoveOldAvatar "${UN}" "boy21.jpg" 33530 4c09908e1b03488055b4d11f43a4b192
  !insertmacro RemoveOldAvatar "${UN}" "boy22.jpg" 33033 7aa7828c6b2219ebdda0d22a091ede2c
  !insertmacro RemoveOldAvatar "${UN}" "boy23.jpg" 30218 ed13041b17a4d0dbdbe59dba1bff2cc3
  !insertmacro RemoveOldAvatar "${UN}" "boy24.jpg" 34055 6358ee4d83e1c1ead1f274472a575d8d
  !insertmacro RemoveOldAvatar "${UN}" "boy25.jpg" 32734 bbf708cf7c00bd43f982a9a46da38fc7
  !insertmacro RemoveOldAvatar "${UN}" "boy26.jpg" 34400 a40e9b870c3db7acb2132ffc9b84c8ae
  !insertmacro RemoveOldAvatar "${UN}" "boy31.jpg" 31191 490b12124bbf5cccfef6b3b058ce6f96
  !insertmacro RemoveOldAvatar "${UN}" "boy32.jpg" 40875 fb6a9f8d44ea13b72ed5133dba87f32f
  !insertmacro RemoveOldAvatar "${UN}" "boy33.jpg" 39699 0466a439469858186bef83a8f70f761b
  !insertmacro RemoveOldAvatar "${UN}" "boy34.jpg" 36124 cae36ce5beaefd15a7794b4025a7904e
  !insertmacro RemoveOldAvatar "${UN}" "boy35.jpg" 38391 1e294d28af6df62b98679b307fa83780
  !insertmacro RemoveOldAvatar "${UN}" "boy36.jpg" 36183 81403b4284146c4e5c7070e974487995
  !insertmacro RemoveOldAvatar "${UN}" "boy37.jpg" 31993 093fbcbec71bbea5c386c10908aae896
  !insertmacro RemoveOldAvatar "${UN}" "boy38.jpg" 39063 546e2b51da6135d1b3ecd145cf1992fe
  !insertmacro RemoveOldAvatar "${UN}" "boy39.jpg" 31739 8674f83e6e598821b90280cb21da5771
  !insertmacro RemoveOldAvatar "${UN}" "boy41.jpg" 32605 6bcc3b949cd61a054294ae46d09dbb22
  !insertmacro RemoveOldAvatar "${UN}" "boy42.jpg" 38166 b8534e2918e8ff1788922996c71e4f56
  !insertmacro RemoveOldAvatar "${UN}" "boy43.jpg" 33755 4c8c7fd4158198712a6b7d0d3067c9be
  !insertmacro RemoveOldAvatar "${UN}" "boy44.jpg" 39118 251d7294394687775687c5e4b773bb88
  !insertmacro RemoveOldAvatar "${UN}" "boy45.jpg" 36091 c04d2909848f1004c15bfb5aff8bec1f
  !insertmacro RemoveOldAvatar "${UN}" "boy46.jpg" 34339 27df1e2d62fb586cf843f61635d87253
  !insertmacro RemoveOldAvatar "${UN}" "boy47.jpg" 36339 8dfe48b613fb6fa12e921c5b4149fb2d
  !insertmacro RemoveOldAvatar "${UN}" "girl11.jpg" 52033 98df85c542a989962a149b77e2d86af4
  !insertmacro RemoveOldAvatar "${UN}" "girl12.jpg" 32923 bb624117f54119b44760e610735a3e7a
  !insertmacro RemoveOldAvatar "${UN}" "girl13.jpg" 35770 1f0d75b8aa270bff4a7bd3708d0e0853
  !insertmacro RemoveOldAvatar "${UN}" "girl14.jpg" 42368 7a3219fb45a4fd9a316eb01e407b8b63
  !insertmacro RemoveOldAvatar "${UN}" "girl15.jpg" 45312 e87a5a9a633b28c407ddba6e855cce89
  !insertmacro RemoveOldAvatar "${UN}" "girl16.jpg" 61255 0f3a374a25e49cd8d84bfc08e9fc279d
  !insertmacro RemoveOldAvatar "${UN}" "girl17.jpg" 37760 64d9d754de0dd5baf3999295ae141d7c
  !insertmacro RemoveOldAvatar "${UN}" "girl21.jpg" 51287 0dbdb81858298bfab68ca74cbb372bca
  !insertmacro RemoveOldAvatar "${UN}" "girl22.jpg" 45881 25fd0462b1eb31f5834aebcd0600b3f9
  !insertmacro RemoveOldAvatar "${UN}" "girl23.jpg" 34720 244ab9f6d2e6f5be1cc4d43d7a7a467d
  !insertmacro RemoveOldAvatar "${UN}" "girl24.jpg" 42373 224c3fc0f0714da976afdaa7e97a069e
  !insertmacro RemoveOldAvatar "${UN}" "girl25.jpg" 36271 e11e2a5ba77f8808d09352b43a93d871
  !insertmacro RemoveOldAvatar "${UN}" "girl26.jpg" 31238 d79467c4a5e8c66fc3b333d73ce70bfc
  !insertmacro RemoveOldAvatar "${UN}" "girl27.jpg" 30631 057b3d35b1420093fe9ab02f453b19fe
  !insertmacro RemoveOldAvatar "${UN}" "girl28.jpg" 40694 9fd87708099f9780afa4bfdabab5f4d9
  !insertmacro RemoveOldAvatar "${UN}" "girl29.jpg" 34050 ec86aa080d1139d26169d90fb6b1e50f
  !insertmacro RemoveOldAvatar "${UN}" "girl31.jpg" 34517 574e4c493dec28504dc3062943cf107f
  !insertmacro RemoveOldAvatar "${UN}" "girl32.jpg" 36096 01664747c945a1543df504df9da39882
  !insertmacro RemoveOldAvatar "${UN}" "girl33.jpg" 35846 7e2bc31f8fe2b00400159ab34ad33fd8
  !insertmacro RemoveOldAvatar "${UN}" "girl34.jpg" 36175 f39634be5127b01934f46707ef3c2e67
  !insertmacro RemoveOldAvatar "${UN}" "girl35.jpg" 36327 88f0fc29a035d586f3e8b4e0c0a7f37a
  !insertmacro RemoveOldAvatar "${UN}" "girl36.jpg" 39025 05903afbdec54c99174da3f1bebbe3e9
  !insertmacro RemoveOldAvatar "${UN}" "girl41.jpg" 35618 65b543c1a9faed4eb6a155dcd31d6fc1
  !insertmacro RemoveOldAvatar "${UN}" "girl42.jpg" 39509 71072dcc5d68be6a17ba8f56836a3df2
  !insertmacro RemoveOldAvatar "${UN}" "girl43.jpg" 32367 119ef05d8ea6b6cbcbea733bcd54b25e
  !insertmacro RemoveOldAvatar "${UN}" "girl44.jpg" 32483 ef4296a224b6c326770c15de1dfeb47b
  !insertmacro RemoveOldAvatar "${UN}" "girl45.jpg" 31021 202a90147003916056fffe4e29667df3
  !insertmacro RemoveOldAvatar "${UN}" "girl46.jpg" 34564 e0960440e97d91eb2d000092def68a4e
  ClearErrors
!macroend
