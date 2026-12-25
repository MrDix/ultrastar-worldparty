; ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~
; UltraStar WorldParty: Player pictures of older versions
; ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~ ~+~

; Up to version 24.09 the game had 56 player pictures. Only these files are
; removed, never other pictures in the folder: they belong to the user. A file
; with one of the names but another size was replaced by the user and stays.
; The list is checked by tests/check_old_avatars.py

!macro RemoveOldAvatar Name Size
  ClearErrors
  FileOpen $R8 "$INSTDIR\avatars\${Name}" r
  ${IfNot} ${Errors}
    FileSeek $R8 0 END $R9
    FileClose $R8
    ${If} $R9 = ${Size}
      Delete "$INSTDIR\avatars\${Name}"
    ${EndIf}
  ${EndIf}
!macroend

!macro RemoveOldAvatars
  !insertmacro RemoveOldAvatar "boy11.jpg" 34342
  !insertmacro RemoveOldAvatar "boy12.jpg" 36251
  !insertmacro RemoveOldAvatar "boy13.jpg" 37758
  !insertmacro RemoveOldAvatar "boy14.jpg" 34335
  !insertmacro RemoveOldAvatar "boy15.jpg" 31866
  !insertmacro RemoveOldAvatar "boy16.jpg" 33701
  !insertmacro RemoveOldAvatar "boy21.jpg" 33530
  !insertmacro RemoveOldAvatar "boy22.jpg" 33033
  !insertmacro RemoveOldAvatar "boy23.jpg" 30218
  !insertmacro RemoveOldAvatar "boy24.jpg" 34055
  !insertmacro RemoveOldAvatar "boy25.jpg" 32734
  !insertmacro RemoveOldAvatar "boy26.jpg" 34400
  !insertmacro RemoveOldAvatar "boy31.jpg" 31191
  !insertmacro RemoveOldAvatar "boy32.jpg" 40875
  !insertmacro RemoveOldAvatar "boy33.jpg" 39699
  !insertmacro RemoveOldAvatar "boy34.jpg" 36124
  !insertmacro RemoveOldAvatar "boy35.jpg" 38391
  !insertmacro RemoveOldAvatar "boy36.jpg" 36183
  !insertmacro RemoveOldAvatar "boy37.jpg" 31993
  !insertmacro RemoveOldAvatar "boy38.jpg" 39063
  !insertmacro RemoveOldAvatar "boy39.jpg" 31739
  !insertmacro RemoveOldAvatar "boy41.jpg" 32605
  !insertmacro RemoveOldAvatar "boy42.jpg" 38166
  !insertmacro RemoveOldAvatar "boy43.jpg" 33755
  !insertmacro RemoveOldAvatar "boy44.jpg" 39118
  !insertmacro RemoveOldAvatar "boy45.jpg" 36091
  !insertmacro RemoveOldAvatar "boy46.jpg" 34339
  !insertmacro RemoveOldAvatar "boy47.jpg" 36339
  !insertmacro RemoveOldAvatar "girl11.jpg" 52033
  !insertmacro RemoveOldAvatar "girl12.jpg" 32923
  !insertmacro RemoveOldAvatar "girl13.jpg" 35770
  !insertmacro RemoveOldAvatar "girl14.jpg" 42368
  !insertmacro RemoveOldAvatar "girl15.jpg" 45312
  !insertmacro RemoveOldAvatar "girl16.jpg" 61255
  !insertmacro RemoveOldAvatar "girl17.jpg" 37760
  !insertmacro RemoveOldAvatar "girl21.jpg" 51287
  !insertmacro RemoveOldAvatar "girl22.jpg" 45881
  !insertmacro RemoveOldAvatar "girl23.jpg" 34720
  !insertmacro RemoveOldAvatar "girl24.jpg" 42373
  !insertmacro RemoveOldAvatar "girl25.jpg" 36271
  !insertmacro RemoveOldAvatar "girl26.jpg" 31238
  !insertmacro RemoveOldAvatar "girl27.jpg" 30631
  !insertmacro RemoveOldAvatar "girl28.jpg" 40694
  !insertmacro RemoveOldAvatar "girl29.jpg" 34050
  !insertmacro RemoveOldAvatar "girl31.jpg" 34517
  !insertmacro RemoveOldAvatar "girl32.jpg" 36096
  !insertmacro RemoveOldAvatar "girl33.jpg" 35846
  !insertmacro RemoveOldAvatar "girl34.jpg" 36175
  !insertmacro RemoveOldAvatar "girl35.jpg" 36327
  !insertmacro RemoveOldAvatar "girl36.jpg" 39025
  !insertmacro RemoveOldAvatar "girl41.jpg" 35618
  !insertmacro RemoveOldAvatar "girl42.jpg" 39509
  !insertmacro RemoveOldAvatar "girl43.jpg" 32367
  !insertmacro RemoveOldAvatar "girl44.jpg" 32483
  !insertmacro RemoveOldAvatar "girl45.jpg" 31021
  !insertmacro RemoveOldAvatar "girl46.jpg" 34564
  ClearErrors
!macroend
