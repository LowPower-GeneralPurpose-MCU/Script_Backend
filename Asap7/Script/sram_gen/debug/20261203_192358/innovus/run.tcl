setMultiCpuUsage -localCpu 8 -cpuPerRemoteHost 1 -remoteHost 0 -keepLicense true
setDistributeHost -local

source Default.globals
set init_design_uniquify 1
init_design

set_dont_touch [get_cells -hier *] true

setDesignMode -topRoutingLayer M5

floorPlan -site asap7sc7p5t -s 58.428 13.500 0.0 0.0 0.0 0.0

clearGlobalNets
globalNetConnect VDD -type pgpin -pin VDD -inst * -module {}
globalNetConnect VSS -type pgpin -pin VSS -inst * -module {}

addWellTap -cell TAPCELL_ASAP7_75t_R -cellInterval 58.428

createPhysicalPin clk -layer 5 -rect 28.482 6.600 28.506 6.900
createPhysicalPin ce_n -layer 5 -rect 28.578 6.600 28.602 6.900
createPhysicalPin we_n -layer 5 -rect 28.674 6.600 28.698 6.900
createPhysicalPin oe_n -layer 5 -rect 28.770 6.600 28.794 6.900
createPhysicalPin sdel[3] -layer 5 -rect 28.866 6.600 28.890 6.900
createPhysicalPin sdel[2] -layer 5 -rect 28.962 6.600 28.986 6.900
createPhysicalPin sdel[1] -layer 5 -rect 29.058 6.600 29.082 6.900
createPhysicalPin sdel[0] -layer 5 -rect 29.154 6.600 29.178 6.900
createPhysicalPin A[0] -layer 5 -rect 29.250 6.600 29.274 6.900
createPhysicalPin A[1] -layer 5 -rect 29.346 6.600 29.370 6.900
createPhysicalPin A[2] -layer 5 -rect 29.442 6.600 29.466 6.900
createPhysicalPin A[3] -layer 5 -rect 29.538 6.600 29.562 6.900
createPhysicalPin A[4] -layer 5 -rect 29.634 6.600 29.658 6.900
createPhysicalPin A[5] -layer 5 -rect 29.730 6.600 29.754 6.900
createPhysicalPin A[6] -layer 5 -rect 29.826 6.600 29.850 6.900
createPhysicalPin A[7] -layer 5 -rect 29.922 6.600 29.946 6.900
createPhysicalPin A[8] -layer 5 -rect 30.018 6.600 30.042 6.900
createPhysicalPin A[9] -layer 5 -rect 30.114 6.600 30.138 6.900
createPhysicalPin A[10] -layer 5 -rect 30.210 6.600 30.234 6.900
# WLT (Word Line Top) pins
createPhysicalPin wlt[0] -allowOutsideBoundary -layer 3 -rect 0.207 -0.150 0.225 13.650
createPhysicalPin wlt[1] -allowOutsideBoundary -layer 3 -rect 0.315 -0.150 0.333 13.650
createPhysicalPin wlt[2] -allowOutsideBoundary -layer 3 -rect 0.423 -0.150 0.441 13.650
createPhysicalPin wlt[3] -allowOutsideBoundary -layer 3 -rect 0.531 -0.150 0.549 13.650
createPhysicalPin wlt[4] -allowOutsideBoundary -layer 3 -rect 0.639 -0.150 0.657 13.650
createPhysicalPin wlt[5] -allowOutsideBoundary -layer 3 -rect 0.747 -0.150 0.765 13.650
createPhysicalPin wlt[6] -allowOutsideBoundary -layer 3 -rect 0.855 -0.150 0.873 13.650
createPhysicalPin wlt[7] -allowOutsideBoundary -layer 3 -rect 0.963 -0.150 0.981 13.650
createPhysicalPin wlt[8] -allowOutsideBoundary -layer 3 -rect 1.071 -0.150 1.089 13.650
createPhysicalPin wlt[9] -allowOutsideBoundary -layer 3 -rect 1.179 -0.150 1.197 13.650
createPhysicalPin wlt[10] -allowOutsideBoundary -layer 3 -rect 1.287 -0.150 1.305 13.650
createPhysicalPin wlt[11] -allowOutsideBoundary -layer 3 -rect 1.395 -0.150 1.413 13.650
createPhysicalPin wlt[12] -allowOutsideBoundary -layer 3 -rect 1.503 -0.150 1.521 13.650
createPhysicalPin wlt[13] -allowOutsideBoundary -layer 3 -rect 1.611 -0.150 1.629 13.650
createPhysicalPin wlt[14] -allowOutsideBoundary -layer 3 -rect 1.719 -0.150 1.737 13.650
createPhysicalPin wlt[15] -allowOutsideBoundary -layer 3 -rect 1.827 -0.150 1.845 13.650
createPhysicalPin wlt[16] -allowOutsideBoundary -layer 3 -rect 1.935 -0.150 1.953 13.650
createPhysicalPin wlt[17] -allowOutsideBoundary -layer 3 -rect 2.043 -0.150 2.061 13.650
createPhysicalPin wlt[18] -allowOutsideBoundary -layer 3 -rect 2.151 -0.150 2.169 13.650
createPhysicalPin wlt[19] -allowOutsideBoundary -layer 3 -rect 2.259 -0.150 2.277 13.650
createPhysicalPin wlt[20] -allowOutsideBoundary -layer 3 -rect 2.367 -0.150 2.385 13.650
createPhysicalPin wlt[21] -allowOutsideBoundary -layer 3 -rect 2.475 -0.150 2.493 13.650
createPhysicalPin wlt[22] -allowOutsideBoundary -layer 3 -rect 2.583 -0.150 2.601 13.650
createPhysicalPin wlt[23] -allowOutsideBoundary -layer 3 -rect 2.691 -0.150 2.709 13.650
createPhysicalPin wlt[24] -allowOutsideBoundary -layer 3 -rect 2.799 -0.150 2.817 13.650
createPhysicalPin wlt[25] -allowOutsideBoundary -layer 3 -rect 2.907 -0.150 2.925 13.650
createPhysicalPin wlt[26] -allowOutsideBoundary -layer 3 -rect 3.015 -0.150 3.033 13.650
createPhysicalPin wlt[27] -allowOutsideBoundary -layer 3 -rect 3.123 -0.150 3.141 13.650
createPhysicalPin wlt[28] -allowOutsideBoundary -layer 3 -rect 3.231 -0.150 3.249 13.650
createPhysicalPin wlt[29] -allowOutsideBoundary -layer 3 -rect 3.339 -0.150 3.357 13.650
createPhysicalPin wlt[30] -allowOutsideBoundary -layer 3 -rect 3.447 -0.150 3.465 13.650
createPhysicalPin wlt[31] -allowOutsideBoundary -layer 3 -rect 3.555 -0.150 3.573 13.650
createPhysicalPin wlt[32] -allowOutsideBoundary -layer 3 -rect 3.663 -0.150 3.681 13.650
createPhysicalPin wlt[33] -allowOutsideBoundary -layer 3 -rect 3.771 -0.150 3.789 13.650
createPhysicalPin wlt[34] -allowOutsideBoundary -layer 3 -rect 3.879 -0.150 3.897 13.650
createPhysicalPin wlt[35] -allowOutsideBoundary -layer 3 -rect 3.987 -0.150 4.005 13.650
createPhysicalPin wlt[36] -allowOutsideBoundary -layer 3 -rect 4.095 -0.150 4.113 13.650
createPhysicalPin wlt[37] -allowOutsideBoundary -layer 3 -rect 4.203 -0.150 4.221 13.650
createPhysicalPin wlt[38] -allowOutsideBoundary -layer 3 -rect 4.311 -0.150 4.329 13.650
createPhysicalPin wlt[39] -allowOutsideBoundary -layer 3 -rect 4.419 -0.150 4.437 13.650
createPhysicalPin wlt[40] -allowOutsideBoundary -layer 3 -rect 4.527 -0.150 4.545 13.650
createPhysicalPin wlt[41] -allowOutsideBoundary -layer 3 -rect 4.635 -0.150 4.653 13.650
createPhysicalPin wlt[42] -allowOutsideBoundary -layer 3 -rect 4.743 -0.150 4.761 13.650
createPhysicalPin wlt[43] -allowOutsideBoundary -layer 3 -rect 4.851 -0.150 4.869 13.650
createPhysicalPin wlt[44] -allowOutsideBoundary -layer 3 -rect 4.959 -0.150 4.977 13.650
createPhysicalPin wlt[45] -allowOutsideBoundary -layer 3 -rect 5.067 -0.150 5.085 13.650
createPhysicalPin wlt[46] -allowOutsideBoundary -layer 3 -rect 5.175 -0.150 5.193 13.650
createPhysicalPin wlt[47] -allowOutsideBoundary -layer 3 -rect 5.283 -0.150 5.301 13.650
createPhysicalPin wlt[48] -allowOutsideBoundary -layer 3 -rect 5.391 -0.150 5.409 13.650
createPhysicalPin wlt[49] -allowOutsideBoundary -layer 3 -rect 5.499 -0.150 5.517 13.650
createPhysicalPin wlt[50] -allowOutsideBoundary -layer 3 -rect 5.607 -0.150 5.625 13.650
createPhysicalPin wlt[51] -allowOutsideBoundary -layer 3 -rect 5.715 -0.150 5.733 13.650
createPhysicalPin wlt[52] -allowOutsideBoundary -layer 3 -rect 5.823 -0.150 5.841 13.650
createPhysicalPin wlt[53] -allowOutsideBoundary -layer 3 -rect 5.931 -0.150 5.949 13.650
createPhysicalPin wlt[54] -allowOutsideBoundary -layer 3 -rect 6.039 -0.150 6.057 13.650
createPhysicalPin wlt[55] -allowOutsideBoundary -layer 3 -rect 6.147 -0.150 6.165 13.650
createPhysicalPin wlt[56] -allowOutsideBoundary -layer 3 -rect 6.255 -0.150 6.273 13.650
createPhysicalPin wlt[57] -allowOutsideBoundary -layer 3 -rect 6.363 -0.150 6.381 13.650
createPhysicalPin wlt[58] -allowOutsideBoundary -layer 3 -rect 6.471 -0.150 6.489 13.650
createPhysicalPin wlt[59] -allowOutsideBoundary -layer 3 -rect 6.579 -0.150 6.597 13.650
createPhysicalPin wlt[60] -allowOutsideBoundary -layer 3 -rect 6.687 -0.150 6.705 13.650
createPhysicalPin wlt[61] -allowOutsideBoundary -layer 3 -rect 6.795 -0.150 6.813 13.650
createPhysicalPin wlt[62] -allowOutsideBoundary -layer 3 -rect 6.903 -0.150 6.921 13.650
createPhysicalPin wlt[63] -allowOutsideBoundary -layer 3 -rect 7.011 -0.150 7.029 13.650
createPhysicalPin wlt[64] -allowOutsideBoundary -layer 3 -rect 7.119 -0.150 7.137 13.650
createPhysicalPin wlt[65] -allowOutsideBoundary -layer 3 -rect 7.227 -0.150 7.245 13.650
createPhysicalPin wlt[66] -allowOutsideBoundary -layer 3 -rect 7.335 -0.150 7.353 13.650
createPhysicalPin wlt[67] -allowOutsideBoundary -layer 3 -rect 7.443 -0.150 7.461 13.650
createPhysicalPin wlt[68] -allowOutsideBoundary -layer 3 -rect 7.551 -0.150 7.569 13.650
createPhysicalPin wlt[69] -allowOutsideBoundary -layer 3 -rect 7.659 -0.150 7.677 13.650
createPhysicalPin wlt[70] -allowOutsideBoundary -layer 3 -rect 7.767 -0.150 7.785 13.650
createPhysicalPin wlt[71] -allowOutsideBoundary -layer 3 -rect 7.875 -0.150 7.893 13.650
createPhysicalPin wlt[72] -allowOutsideBoundary -layer 3 -rect 7.983 -0.150 8.001 13.650
createPhysicalPin wlt[73] -allowOutsideBoundary -layer 3 -rect 8.091 -0.150 8.109 13.650
createPhysicalPin wlt[74] -allowOutsideBoundary -layer 3 -rect 8.199 -0.150 8.217 13.650
createPhysicalPin wlt[75] -allowOutsideBoundary -layer 3 -rect 8.307 -0.150 8.325 13.650
createPhysicalPin wlt[76] -allowOutsideBoundary -layer 3 -rect 8.415 -0.150 8.433 13.650
createPhysicalPin wlt[77] -allowOutsideBoundary -layer 3 -rect 8.523 -0.150 8.541 13.650
createPhysicalPin wlt[78] -allowOutsideBoundary -layer 3 -rect 8.631 -0.150 8.649 13.650
createPhysicalPin wlt[79] -allowOutsideBoundary -layer 3 -rect 8.739 -0.150 8.757 13.650
createPhysicalPin wlt[80] -allowOutsideBoundary -layer 3 -rect 8.847 -0.150 8.865 13.650
createPhysicalPin wlt[81] -allowOutsideBoundary -layer 3 -rect 8.955 -0.150 8.973 13.650
createPhysicalPin wlt[82] -allowOutsideBoundary -layer 3 -rect 9.063 -0.150 9.081 13.650
createPhysicalPin wlt[83] -allowOutsideBoundary -layer 3 -rect 9.171 -0.150 9.189 13.650
createPhysicalPin wlt[84] -allowOutsideBoundary -layer 3 -rect 9.279 -0.150 9.297 13.650
createPhysicalPin wlt[85] -allowOutsideBoundary -layer 3 -rect 9.387 -0.150 9.405 13.650
createPhysicalPin wlt[86] -allowOutsideBoundary -layer 3 -rect 9.495 -0.150 9.513 13.650
createPhysicalPin wlt[87] -allowOutsideBoundary -layer 3 -rect 9.603 -0.150 9.621 13.650
createPhysicalPin wlt[88] -allowOutsideBoundary -layer 3 -rect 9.711 -0.150 9.729 13.650
createPhysicalPin wlt[89] -allowOutsideBoundary -layer 3 -rect 9.819 -0.150 9.837 13.650
createPhysicalPin wlt[90] -allowOutsideBoundary -layer 3 -rect 9.927 -0.150 9.945 13.650
createPhysicalPin wlt[91] -allowOutsideBoundary -layer 3 -rect 10.035 -0.150 10.053 13.650
createPhysicalPin wlt[92] -allowOutsideBoundary -layer 3 -rect 10.143 -0.150 10.161 13.650
createPhysicalPin wlt[93] -allowOutsideBoundary -layer 3 -rect 10.251 -0.150 10.269 13.650
createPhysicalPin wlt[94] -allowOutsideBoundary -layer 3 -rect 10.359 -0.150 10.377 13.650
createPhysicalPin wlt[95] -allowOutsideBoundary -layer 3 -rect 10.467 -0.150 10.485 13.650
createPhysicalPin wlt[96] -allowOutsideBoundary -layer 3 -rect 10.575 -0.150 10.593 13.650
createPhysicalPin wlt[97] -allowOutsideBoundary -layer 3 -rect 10.683 -0.150 10.701 13.650
createPhysicalPin wlt[98] -allowOutsideBoundary -layer 3 -rect 10.791 -0.150 10.809 13.650
createPhysicalPin wlt[99] -allowOutsideBoundary -layer 3 -rect 10.899 -0.150 10.917 13.650
createPhysicalPin wlt[100] -allowOutsideBoundary -layer 3 -rect 11.007 -0.150 11.025 13.650
createPhysicalPin wlt[101] -allowOutsideBoundary -layer 3 -rect 11.115 -0.150 11.133 13.650
createPhysicalPin wlt[102] -allowOutsideBoundary -layer 3 -rect 11.223 -0.150 11.241 13.650
createPhysicalPin wlt[103] -allowOutsideBoundary -layer 3 -rect 11.331 -0.150 11.349 13.650
createPhysicalPin wlt[104] -allowOutsideBoundary -layer 3 -rect 11.439 -0.150 11.457 13.650
createPhysicalPin wlt[105] -allowOutsideBoundary -layer 3 -rect 11.547 -0.150 11.565 13.650
createPhysicalPin wlt[106] -allowOutsideBoundary -layer 3 -rect 11.655 -0.150 11.673 13.650
createPhysicalPin wlt[107] -allowOutsideBoundary -layer 3 -rect 11.763 -0.150 11.781 13.650
createPhysicalPin wlt[108] -allowOutsideBoundary -layer 3 -rect 11.871 -0.150 11.889 13.650
createPhysicalPin wlt[109] -allowOutsideBoundary -layer 3 -rect 11.979 -0.150 11.997 13.650
createPhysicalPin wlt[110] -allowOutsideBoundary -layer 3 -rect 12.087 -0.150 12.105 13.650
createPhysicalPin wlt[111] -allowOutsideBoundary -layer 3 -rect 12.195 -0.150 12.213 13.650
createPhysicalPin wlt[112] -allowOutsideBoundary -layer 3 -rect 12.303 -0.150 12.321 13.650
createPhysicalPin wlt[113] -allowOutsideBoundary -layer 3 -rect 12.411 -0.150 12.429 13.650
createPhysicalPin wlt[114] -allowOutsideBoundary -layer 3 -rect 12.519 -0.150 12.537 13.650
createPhysicalPin wlt[115] -allowOutsideBoundary -layer 3 -rect 12.627 -0.150 12.645 13.650
createPhysicalPin wlt[116] -allowOutsideBoundary -layer 3 -rect 12.735 -0.150 12.753 13.650
createPhysicalPin wlt[117] -allowOutsideBoundary -layer 3 -rect 12.843 -0.150 12.861 13.650
createPhysicalPin wlt[118] -allowOutsideBoundary -layer 3 -rect 12.951 -0.150 12.969 13.650
createPhysicalPin wlt[119] -allowOutsideBoundary -layer 3 -rect 13.059 -0.150 13.077 13.650
createPhysicalPin wlt[120] -allowOutsideBoundary -layer 3 -rect 13.167 -0.150 13.185 13.650
createPhysicalPin wlt[121] -allowOutsideBoundary -layer 3 -rect 13.275 -0.150 13.293 13.650
createPhysicalPin wlt[122] -allowOutsideBoundary -layer 3 -rect 13.383 -0.150 13.401 13.650
createPhysicalPin wlt[123] -allowOutsideBoundary -layer 3 -rect 13.491 -0.150 13.509 13.650
createPhysicalPin wlt[124] -allowOutsideBoundary -layer 3 -rect 13.599 -0.150 13.617 13.650
createPhysicalPin wlt[125] -allowOutsideBoundary -layer 3 -rect 13.707 -0.150 13.725 13.650
createPhysicalPin wlt[126] -allowOutsideBoundary -layer 3 -rect 13.815 -0.150 13.833 13.650
createPhysicalPin wlt[127] -allowOutsideBoundary -layer 3 -rect 13.923 -0.150 13.941 13.650
createPhysicalPin wlt[128] -allowOutsideBoundary -layer 3 -rect 14.031 -0.150 14.049 13.650
createPhysicalPin wlt[129] -allowOutsideBoundary -layer 3 -rect 14.139 -0.150 14.157 13.650
createPhysicalPin wlt[130] -allowOutsideBoundary -layer 3 -rect 14.247 -0.150 14.265 13.650
createPhysicalPin wlt[131] -allowOutsideBoundary -layer 3 -rect 14.355 -0.150 14.373 13.650
createPhysicalPin wlt[132] -allowOutsideBoundary -layer 3 -rect 14.463 -0.150 14.481 13.650
createPhysicalPin wlt[133] -allowOutsideBoundary -layer 3 -rect 14.571 -0.150 14.589 13.650
createPhysicalPin wlt[134] -allowOutsideBoundary -layer 3 -rect 14.679 -0.150 14.697 13.650
createPhysicalPin wlt[135] -allowOutsideBoundary -layer 3 -rect 14.787 -0.150 14.805 13.650
createPhysicalPin wlt[136] -allowOutsideBoundary -layer 3 -rect 14.895 -0.150 14.913 13.650
createPhysicalPin wlt[137] -allowOutsideBoundary -layer 3 -rect 15.003 -0.150 15.021 13.650
createPhysicalPin wlt[138] -allowOutsideBoundary -layer 3 -rect 15.111 -0.150 15.129 13.650
createPhysicalPin wlt[139] -allowOutsideBoundary -layer 3 -rect 15.219 -0.150 15.237 13.650
createPhysicalPin wlt[140] -allowOutsideBoundary -layer 3 -rect 15.327 -0.150 15.345 13.650
createPhysicalPin wlt[141] -allowOutsideBoundary -layer 3 -rect 15.435 -0.150 15.453 13.650
createPhysicalPin wlt[142] -allowOutsideBoundary -layer 3 -rect 15.543 -0.150 15.561 13.650
createPhysicalPin wlt[143] -allowOutsideBoundary -layer 3 -rect 15.651 -0.150 15.669 13.650
createPhysicalPin wlt[144] -allowOutsideBoundary -layer 3 -rect 15.759 -0.150 15.777 13.650
createPhysicalPin wlt[145] -allowOutsideBoundary -layer 3 -rect 15.867 -0.150 15.885 13.650
createPhysicalPin wlt[146] -allowOutsideBoundary -layer 3 -rect 15.975 -0.150 15.993 13.650
createPhysicalPin wlt[147] -allowOutsideBoundary -layer 3 -rect 16.083 -0.150 16.101 13.650
createPhysicalPin wlt[148] -allowOutsideBoundary -layer 3 -rect 16.191 -0.150 16.209 13.650
createPhysicalPin wlt[149] -allowOutsideBoundary -layer 3 -rect 16.299 -0.150 16.317 13.650
createPhysicalPin wlt[150] -allowOutsideBoundary -layer 3 -rect 16.407 -0.150 16.425 13.650
createPhysicalPin wlt[151] -allowOutsideBoundary -layer 3 -rect 16.515 -0.150 16.533 13.650
createPhysicalPin wlt[152] -allowOutsideBoundary -layer 3 -rect 16.623 -0.150 16.641 13.650
createPhysicalPin wlt[153] -allowOutsideBoundary -layer 3 -rect 16.731 -0.150 16.749 13.650
createPhysicalPin wlt[154] -allowOutsideBoundary -layer 3 -rect 16.839 -0.150 16.857 13.650
createPhysicalPin wlt[155] -allowOutsideBoundary -layer 3 -rect 16.947 -0.150 16.965 13.650
createPhysicalPin wlt[156] -allowOutsideBoundary -layer 3 -rect 17.055 -0.150 17.073 13.650
createPhysicalPin wlt[157] -allowOutsideBoundary -layer 3 -rect 17.163 -0.150 17.181 13.650
createPhysicalPin wlt[158] -allowOutsideBoundary -layer 3 -rect 17.271 -0.150 17.289 13.650
createPhysicalPin wlt[159] -allowOutsideBoundary -layer 3 -rect 17.379 -0.150 17.397 13.650
createPhysicalPin wlt[160] -allowOutsideBoundary -layer 3 -rect 17.487 -0.150 17.505 13.650
createPhysicalPin wlt[161] -allowOutsideBoundary -layer 3 -rect 17.595 -0.150 17.613 13.650
createPhysicalPin wlt[162] -allowOutsideBoundary -layer 3 -rect 17.703 -0.150 17.721 13.650
createPhysicalPin wlt[163] -allowOutsideBoundary -layer 3 -rect 17.811 -0.150 17.829 13.650
createPhysicalPin wlt[164] -allowOutsideBoundary -layer 3 -rect 17.919 -0.150 17.937 13.650
createPhysicalPin wlt[165] -allowOutsideBoundary -layer 3 -rect 18.027 -0.150 18.045 13.650
createPhysicalPin wlt[166] -allowOutsideBoundary -layer 3 -rect 18.135 -0.150 18.153 13.650
createPhysicalPin wlt[167] -allowOutsideBoundary -layer 3 -rect 18.243 -0.150 18.261 13.650
createPhysicalPin wlt[168] -allowOutsideBoundary -layer 3 -rect 18.351 -0.150 18.369 13.650
createPhysicalPin wlt[169] -allowOutsideBoundary -layer 3 -rect 18.459 -0.150 18.477 13.650
createPhysicalPin wlt[170] -allowOutsideBoundary -layer 3 -rect 18.567 -0.150 18.585 13.650
createPhysicalPin wlt[171] -allowOutsideBoundary -layer 3 -rect 18.675 -0.150 18.693 13.650
createPhysicalPin wlt[172] -allowOutsideBoundary -layer 3 -rect 18.783 -0.150 18.801 13.650
createPhysicalPin wlt[173] -allowOutsideBoundary -layer 3 -rect 18.891 -0.150 18.909 13.650
createPhysicalPin wlt[174] -allowOutsideBoundary -layer 3 -rect 18.999 -0.150 19.017 13.650
createPhysicalPin wlt[175] -allowOutsideBoundary -layer 3 -rect 19.107 -0.150 19.125 13.650
createPhysicalPin wlt[176] -allowOutsideBoundary -layer 3 -rect 19.215 -0.150 19.233 13.650
createPhysicalPin wlt[177] -allowOutsideBoundary -layer 3 -rect 19.323 -0.150 19.341 13.650
createPhysicalPin wlt[178] -allowOutsideBoundary -layer 3 -rect 19.431 -0.150 19.449 13.650
createPhysicalPin wlt[179] -allowOutsideBoundary -layer 3 -rect 19.539 -0.150 19.557 13.650
createPhysicalPin wlt[180] -allowOutsideBoundary -layer 3 -rect 19.647 -0.150 19.665 13.650
createPhysicalPin wlt[181] -allowOutsideBoundary -layer 3 -rect 19.755 -0.150 19.773 13.650
createPhysicalPin wlt[182] -allowOutsideBoundary -layer 3 -rect 19.863 -0.150 19.881 13.650
createPhysicalPin wlt[183] -allowOutsideBoundary -layer 3 -rect 19.971 -0.150 19.989 13.650
createPhysicalPin wlt[184] -allowOutsideBoundary -layer 3 -rect 20.079 -0.150 20.097 13.650
createPhysicalPin wlt[185] -allowOutsideBoundary -layer 3 -rect 20.187 -0.150 20.205 13.650
createPhysicalPin wlt[186] -allowOutsideBoundary -layer 3 -rect 20.295 -0.150 20.313 13.650
createPhysicalPin wlt[187] -allowOutsideBoundary -layer 3 -rect 20.403 -0.150 20.421 13.650
createPhysicalPin wlt[188] -allowOutsideBoundary -layer 3 -rect 20.511 -0.150 20.529 13.650
createPhysicalPin wlt[189] -allowOutsideBoundary -layer 3 -rect 20.619 -0.150 20.637 13.650
createPhysicalPin wlt[190] -allowOutsideBoundary -layer 3 -rect 20.727 -0.150 20.745 13.650
createPhysicalPin wlt[191] -allowOutsideBoundary -layer 3 -rect 20.835 -0.150 20.853 13.650
createPhysicalPin wlt[192] -allowOutsideBoundary -layer 3 -rect 20.943 -0.150 20.961 13.650
createPhysicalPin wlt[193] -allowOutsideBoundary -layer 3 -rect 21.051 -0.150 21.069 13.650
createPhysicalPin wlt[194] -allowOutsideBoundary -layer 3 -rect 21.159 -0.150 21.177 13.650
createPhysicalPin wlt[195] -allowOutsideBoundary -layer 3 -rect 21.267 -0.150 21.285 13.650
createPhysicalPin wlt[196] -allowOutsideBoundary -layer 3 -rect 21.375 -0.150 21.393 13.650
createPhysicalPin wlt[197] -allowOutsideBoundary -layer 3 -rect 21.483 -0.150 21.501 13.650
createPhysicalPin wlt[198] -allowOutsideBoundary -layer 3 -rect 21.591 -0.150 21.609 13.650
createPhysicalPin wlt[199] -allowOutsideBoundary -layer 3 -rect 21.699 -0.150 21.717 13.650
createPhysicalPin wlt[200] -allowOutsideBoundary -layer 3 -rect 21.807 -0.150 21.825 13.650
createPhysicalPin wlt[201] -allowOutsideBoundary -layer 3 -rect 21.915 -0.150 21.933 13.650
createPhysicalPin wlt[202] -allowOutsideBoundary -layer 3 -rect 22.023 -0.150 22.041 13.650
createPhysicalPin wlt[203] -allowOutsideBoundary -layer 3 -rect 22.131 -0.150 22.149 13.650
createPhysicalPin wlt[204] -allowOutsideBoundary -layer 3 -rect 22.239 -0.150 22.257 13.650
createPhysicalPin wlt[205] -allowOutsideBoundary -layer 3 -rect 22.347 -0.150 22.365 13.650
createPhysicalPin wlt[206] -allowOutsideBoundary -layer 3 -rect 22.455 -0.150 22.473 13.650
createPhysicalPin wlt[207] -allowOutsideBoundary -layer 3 -rect 22.563 -0.150 22.581 13.650
createPhysicalPin wlt[208] -allowOutsideBoundary -layer 3 -rect 22.671 -0.150 22.689 13.650
createPhysicalPin wlt[209] -allowOutsideBoundary -layer 3 -rect 22.779 -0.150 22.797 13.650
createPhysicalPin wlt[210] -allowOutsideBoundary -layer 3 -rect 22.887 -0.150 22.905 13.650
createPhysicalPin wlt[211] -allowOutsideBoundary -layer 3 -rect 22.995 -0.150 23.013 13.650
createPhysicalPin wlt[212] -allowOutsideBoundary -layer 3 -rect 23.103 -0.150 23.121 13.650
createPhysicalPin wlt[213] -allowOutsideBoundary -layer 3 -rect 23.211 -0.150 23.229 13.650
createPhysicalPin wlt[214] -allowOutsideBoundary -layer 3 -rect 23.319 -0.150 23.337 13.650
createPhysicalPin wlt[215] -allowOutsideBoundary -layer 3 -rect 23.427 -0.150 23.445 13.650
createPhysicalPin wlt[216] -allowOutsideBoundary -layer 3 -rect 23.535 -0.150 23.553 13.650
createPhysicalPin wlt[217] -allowOutsideBoundary -layer 3 -rect 23.643 -0.150 23.661 13.650
createPhysicalPin wlt[218] -allowOutsideBoundary -layer 3 -rect 23.751 -0.150 23.769 13.650
createPhysicalPin wlt[219] -allowOutsideBoundary -layer 3 -rect 23.859 -0.150 23.877 13.650
createPhysicalPin wlt[220] -allowOutsideBoundary -layer 3 -rect 23.967 -0.150 23.985 13.650
createPhysicalPin wlt[221] -allowOutsideBoundary -layer 3 -rect 24.075 -0.150 24.093 13.650
createPhysicalPin wlt[222] -allowOutsideBoundary -layer 3 -rect 24.183 -0.150 24.201 13.650
createPhysicalPin wlt[223] -allowOutsideBoundary -layer 3 -rect 24.291 -0.150 24.309 13.650
createPhysicalPin wlt[224] -allowOutsideBoundary -layer 3 -rect 24.399 -0.150 24.417 13.650
createPhysicalPin wlt[225] -allowOutsideBoundary -layer 3 -rect 24.507 -0.150 24.525 13.650
createPhysicalPin wlt[226] -allowOutsideBoundary -layer 3 -rect 24.615 -0.150 24.633 13.650
createPhysicalPin wlt[227] -allowOutsideBoundary -layer 3 -rect 24.723 -0.150 24.741 13.650
createPhysicalPin wlt[228] -allowOutsideBoundary -layer 3 -rect 24.831 -0.150 24.849 13.650
createPhysicalPin wlt[229] -allowOutsideBoundary -layer 3 -rect 24.939 -0.150 24.957 13.650
createPhysicalPin wlt[230] -allowOutsideBoundary -layer 3 -rect 25.047 -0.150 25.065 13.650
createPhysicalPin wlt[231] -allowOutsideBoundary -layer 3 -rect 25.155 -0.150 25.173 13.650
createPhysicalPin wlt[232] -allowOutsideBoundary -layer 3 -rect 25.263 -0.150 25.281 13.650
createPhysicalPin wlt[233] -allowOutsideBoundary -layer 3 -rect 25.371 -0.150 25.389 13.650
createPhysicalPin wlt[234] -allowOutsideBoundary -layer 3 -rect 25.479 -0.150 25.497 13.650
createPhysicalPin wlt[235] -allowOutsideBoundary -layer 3 -rect 25.587 -0.150 25.605 13.650
createPhysicalPin wlt[236] -allowOutsideBoundary -layer 3 -rect 25.695 -0.150 25.713 13.650
createPhysicalPin wlt[237] -allowOutsideBoundary -layer 3 -rect 25.803 -0.150 25.821 13.650
createPhysicalPin wlt[238] -allowOutsideBoundary -layer 3 -rect 25.911 -0.150 25.929 13.650
createPhysicalPin wlt[239] -allowOutsideBoundary -layer 3 -rect 26.019 -0.150 26.037 13.650
createPhysicalPin wlt[240] -allowOutsideBoundary -layer 3 -rect 26.127 -0.150 26.145 13.650
createPhysicalPin wlt[241] -allowOutsideBoundary -layer 3 -rect 26.235 -0.150 26.253 13.650
createPhysicalPin wlt[242] -allowOutsideBoundary -layer 3 -rect 26.343 -0.150 26.361 13.650
createPhysicalPin wlt[243] -allowOutsideBoundary -layer 3 -rect 26.451 -0.150 26.469 13.650
createPhysicalPin wlt[244] -allowOutsideBoundary -layer 3 -rect 26.559 -0.150 26.577 13.650
createPhysicalPin wlt[245] -allowOutsideBoundary -layer 3 -rect 26.667 -0.150 26.685 13.650
createPhysicalPin wlt[246] -allowOutsideBoundary -layer 3 -rect 26.775 -0.150 26.793 13.650
createPhysicalPin wlt[247] -allowOutsideBoundary -layer 3 -rect 26.883 -0.150 26.901 13.650
createPhysicalPin wlt[248] -allowOutsideBoundary -layer 3 -rect 26.991 -0.150 27.009 13.650
createPhysicalPin wlt[249] -allowOutsideBoundary -layer 3 -rect 27.099 -0.150 27.117 13.650
createPhysicalPin wlt[250] -allowOutsideBoundary -layer 3 -rect 27.207 -0.150 27.225 13.650
createPhysicalPin wlt[251] -allowOutsideBoundary -layer 3 -rect 27.315 -0.150 27.333 13.650
createPhysicalPin wlt[252] -allowOutsideBoundary -layer 3 -rect 27.423 -0.150 27.441 13.650
createPhysicalPin wlt[253] -allowOutsideBoundary -layer 3 -rect 27.531 -0.150 27.549 13.650
createPhysicalPin wlt[254] -allowOutsideBoundary -layer 3 -rect 27.639 -0.150 27.657 13.650
createPhysicalPin wlt[255] -allowOutsideBoundary -layer 3 -rect 27.747 -0.150 27.765 13.650

# blprechtn pin
createPhysicalPin blprechtn[0] -allowOutsideBoundary -layer 3 -rect 28.068 -0.150 28.086 13.650

# yseltn pins
createPhysicalPin yseltn[0] -allowOutsideBoundary -layer 3 -rect 28.140 -0.150 28.158 13.650
createPhysicalPin yseltn[1] -allowOutsideBoundary -layer 3 -rect 28.176 -0.150 28.194 13.650
createPhysicalPin yseltn[2] -allowOutsideBoundary -layer 3 -rect 28.212 -0.150 28.230 13.650
createPhysicalPin yseltn[3] -allowOutsideBoundary -layer 3 -rect 28.248 -0.150 28.266 13.650

# yselt pins
createPhysicalPin yselt[0] -allowOutsideBoundary -layer 3 -rect 28.284 -0.150 28.302 13.650
createPhysicalPin yselt[1] -allowOutsideBoundary -layer 3 -rect 28.320 -0.150 28.338 13.650
createPhysicalPin yselt[2] -allowOutsideBoundary -layer 3 -rect 28.356 -0.150 28.374 13.650
createPhysicalPin yselt[3] -allowOutsideBoundary -layer 3 -rect 28.392 -0.150 28.410 13.650
# Control signal pins
createPhysicalPin wrena[0] -allowOutsideBoundary -layer 3 -rect 28.665 -0.150 28.683 13.650
createPhysicalPin saprechn[0] -allowOutsideBoundary -layer 3 -rect 28.737 -0.150 28.755 13.650
createPhysicalPin sae[0] -allowOutsideBoundary -layer 3 -rect 28.773 -0.150 28.791 13.650
createPhysicalPin wrenan[0] -allowOutsideBoundary -layer 3 -rect 28.809 -0.150 28.827 13.650
createPhysicalPin oeb_out[0] -allowOutsideBoundary -layer 3 -rect 29.644 -0.150 29.662 13.650
createPhysicalPin oe_out[0] -allowOutsideBoundary -layer 3 -rect 29.865 -0.150 29.883 13.650

# Address pins


# yselb pins
createPhysicalPin yselb[0] -allowOutsideBoundary -layer 3 -rect 30.018 -0.150 30.036 13.650
createPhysicalPin yselb[1] -allowOutsideBoundary -layer 3 -rect 30.054 -0.150 30.072 13.650
createPhysicalPin yselb[2] -allowOutsideBoundary -layer 3 -rect 30.090 -0.150 30.108 13.650
createPhysicalPin yselb[3] -allowOutsideBoundary -layer 3 -rect 30.126 -0.150 30.144 13.650

# yselbn pins
createPhysicalPin yselbn[0] -allowOutsideBoundary -layer 3 -rect 30.162 -0.150 30.180 13.650
createPhysicalPin yselbn[1] -allowOutsideBoundary -layer 3 -rect 30.198 -0.150 30.216 13.650
createPhysicalPin yselbn[2] -allowOutsideBoundary -layer 3 -rect 30.234 -0.150 30.252 13.650
createPhysicalPin yselbn[3] -allowOutsideBoundary -layer 3 -rect 30.270 -0.150 30.288 13.650

# blprechbn pin
createPhysicalPin blprechbn[0] -allowOutsideBoundary -layer 3 -rect 30.342 -0.150 30.360 13.650
# WLB (Word Line Bottom) pins
createPhysicalPin wlb[0] -allowOutsideBoundary -layer 3 -rect 30.663 -0.150 30.681 13.650
createPhysicalPin wlb[1] -allowOutsideBoundary -layer 3 -rect 30.771 -0.150 30.789 13.650
createPhysicalPin wlb[2] -allowOutsideBoundary -layer 3 -rect 30.879 -0.150 30.897 13.650
createPhysicalPin wlb[3] -allowOutsideBoundary -layer 3 -rect 30.987 -0.150 31.005 13.650
createPhysicalPin wlb[4] -allowOutsideBoundary -layer 3 -rect 31.095 -0.150 31.113 13.650
createPhysicalPin wlb[5] -allowOutsideBoundary -layer 3 -rect 31.203 -0.150 31.221 13.650
createPhysicalPin wlb[6] -allowOutsideBoundary -layer 3 -rect 31.311 -0.150 31.329 13.650
createPhysicalPin wlb[7] -allowOutsideBoundary -layer 3 -rect 31.419 -0.150 31.437 13.650
createPhysicalPin wlb[8] -allowOutsideBoundary -layer 3 -rect 31.527 -0.150 31.545 13.650
createPhysicalPin wlb[9] -allowOutsideBoundary -layer 3 -rect 31.635 -0.150 31.653 13.650
createPhysicalPin wlb[10] -allowOutsideBoundary -layer 3 -rect 31.743 -0.150 31.761 13.650
createPhysicalPin wlb[11] -allowOutsideBoundary -layer 3 -rect 31.851 -0.150 31.869 13.650
createPhysicalPin wlb[12] -allowOutsideBoundary -layer 3 -rect 31.959 -0.150 31.977 13.650
createPhysicalPin wlb[13] -allowOutsideBoundary -layer 3 -rect 32.067 -0.150 32.085 13.650
createPhysicalPin wlb[14] -allowOutsideBoundary -layer 3 -rect 32.175 -0.150 32.193 13.650
createPhysicalPin wlb[15] -allowOutsideBoundary -layer 3 -rect 32.283 -0.150 32.301 13.650
createPhysicalPin wlb[16] -allowOutsideBoundary -layer 3 -rect 32.391 -0.150 32.409 13.650
createPhysicalPin wlb[17] -allowOutsideBoundary -layer 3 -rect 32.499 -0.150 32.517 13.650
createPhysicalPin wlb[18] -allowOutsideBoundary -layer 3 -rect 32.607 -0.150 32.625 13.650
createPhysicalPin wlb[19] -allowOutsideBoundary -layer 3 -rect 32.715 -0.150 32.733 13.650
createPhysicalPin wlb[20] -allowOutsideBoundary -layer 3 -rect 32.823 -0.150 32.841 13.650
createPhysicalPin wlb[21] -allowOutsideBoundary -layer 3 -rect 32.931 -0.150 32.949 13.650
createPhysicalPin wlb[22] -allowOutsideBoundary -layer 3 -rect 33.039 -0.150 33.057 13.650
createPhysicalPin wlb[23] -allowOutsideBoundary -layer 3 -rect 33.147 -0.150 33.165 13.650
createPhysicalPin wlb[24] -allowOutsideBoundary -layer 3 -rect 33.255 -0.150 33.273 13.650
createPhysicalPin wlb[25] -allowOutsideBoundary -layer 3 -rect 33.363 -0.150 33.381 13.650
createPhysicalPin wlb[26] -allowOutsideBoundary -layer 3 -rect 33.471 -0.150 33.489 13.650
createPhysicalPin wlb[27] -allowOutsideBoundary -layer 3 -rect 33.579 -0.150 33.597 13.650
createPhysicalPin wlb[28] -allowOutsideBoundary -layer 3 -rect 33.687 -0.150 33.705 13.650
createPhysicalPin wlb[29] -allowOutsideBoundary -layer 3 -rect 33.795 -0.150 33.813 13.650
createPhysicalPin wlb[30] -allowOutsideBoundary -layer 3 -rect 33.903 -0.150 33.921 13.650
createPhysicalPin wlb[31] -allowOutsideBoundary -layer 3 -rect 34.011 -0.150 34.029 13.650
createPhysicalPin wlb[32] -allowOutsideBoundary -layer 3 -rect 34.119 -0.150 34.137 13.650
createPhysicalPin wlb[33] -allowOutsideBoundary -layer 3 -rect 34.227 -0.150 34.245 13.650
createPhysicalPin wlb[34] -allowOutsideBoundary -layer 3 -rect 34.335 -0.150 34.353 13.650
createPhysicalPin wlb[35] -allowOutsideBoundary -layer 3 -rect 34.443 -0.150 34.461 13.650
createPhysicalPin wlb[36] -allowOutsideBoundary -layer 3 -rect 34.551 -0.150 34.569 13.650
createPhysicalPin wlb[37] -allowOutsideBoundary -layer 3 -rect 34.659 -0.150 34.677 13.650
createPhysicalPin wlb[38] -allowOutsideBoundary -layer 3 -rect 34.767 -0.150 34.785 13.650
createPhysicalPin wlb[39] -allowOutsideBoundary -layer 3 -rect 34.875 -0.150 34.893 13.650
createPhysicalPin wlb[40] -allowOutsideBoundary -layer 3 -rect 34.983 -0.150 35.001 13.650
createPhysicalPin wlb[41] -allowOutsideBoundary -layer 3 -rect 35.091 -0.150 35.109 13.650
createPhysicalPin wlb[42] -allowOutsideBoundary -layer 3 -rect 35.199 -0.150 35.217 13.650
createPhysicalPin wlb[43] -allowOutsideBoundary -layer 3 -rect 35.307 -0.150 35.325 13.650
createPhysicalPin wlb[44] -allowOutsideBoundary -layer 3 -rect 35.415 -0.150 35.433 13.650
createPhysicalPin wlb[45] -allowOutsideBoundary -layer 3 -rect 35.523 -0.150 35.541 13.650
createPhysicalPin wlb[46] -allowOutsideBoundary -layer 3 -rect 35.631 -0.150 35.649 13.650
createPhysicalPin wlb[47] -allowOutsideBoundary -layer 3 -rect 35.739 -0.150 35.757 13.650
createPhysicalPin wlb[48] -allowOutsideBoundary -layer 3 -rect 35.847 -0.150 35.865 13.650
createPhysicalPin wlb[49] -allowOutsideBoundary -layer 3 -rect 35.955 -0.150 35.973 13.650
createPhysicalPin wlb[50] -allowOutsideBoundary -layer 3 -rect 36.063 -0.150 36.081 13.650
createPhysicalPin wlb[51] -allowOutsideBoundary -layer 3 -rect 36.171 -0.150 36.189 13.650
createPhysicalPin wlb[52] -allowOutsideBoundary -layer 3 -rect 36.279 -0.150 36.297 13.650
createPhysicalPin wlb[53] -allowOutsideBoundary -layer 3 -rect 36.387 -0.150 36.405 13.650
createPhysicalPin wlb[54] -allowOutsideBoundary -layer 3 -rect 36.495 -0.150 36.513 13.650
createPhysicalPin wlb[55] -allowOutsideBoundary -layer 3 -rect 36.603 -0.150 36.621 13.650
createPhysicalPin wlb[56] -allowOutsideBoundary -layer 3 -rect 36.711 -0.150 36.729 13.650
createPhysicalPin wlb[57] -allowOutsideBoundary -layer 3 -rect 36.819 -0.150 36.837 13.650
createPhysicalPin wlb[58] -allowOutsideBoundary -layer 3 -rect 36.927 -0.150 36.945 13.650
createPhysicalPin wlb[59] -allowOutsideBoundary -layer 3 -rect 37.035 -0.150 37.053 13.650
createPhysicalPin wlb[60] -allowOutsideBoundary -layer 3 -rect 37.143 -0.150 37.161 13.650
createPhysicalPin wlb[61] -allowOutsideBoundary -layer 3 -rect 37.251 -0.150 37.269 13.650
createPhysicalPin wlb[62] -allowOutsideBoundary -layer 3 -rect 37.359 -0.150 37.377 13.650
createPhysicalPin wlb[63] -allowOutsideBoundary -layer 3 -rect 37.467 -0.150 37.485 13.650
createPhysicalPin wlb[64] -allowOutsideBoundary -layer 3 -rect 37.575 -0.150 37.593 13.650
createPhysicalPin wlb[65] -allowOutsideBoundary -layer 3 -rect 37.683 -0.150 37.701 13.650
createPhysicalPin wlb[66] -allowOutsideBoundary -layer 3 -rect 37.791 -0.150 37.809 13.650
createPhysicalPin wlb[67] -allowOutsideBoundary -layer 3 -rect 37.899 -0.150 37.917 13.650
createPhysicalPin wlb[68] -allowOutsideBoundary -layer 3 -rect 38.007 -0.150 38.025 13.650
createPhysicalPin wlb[69] -allowOutsideBoundary -layer 3 -rect 38.115 -0.150 38.133 13.650
createPhysicalPin wlb[70] -allowOutsideBoundary -layer 3 -rect 38.223 -0.150 38.241 13.650
createPhysicalPin wlb[71] -allowOutsideBoundary -layer 3 -rect 38.331 -0.150 38.349 13.650
createPhysicalPin wlb[72] -allowOutsideBoundary -layer 3 -rect 38.439 -0.150 38.457 13.650
createPhysicalPin wlb[73] -allowOutsideBoundary -layer 3 -rect 38.547 -0.150 38.565 13.650
createPhysicalPin wlb[74] -allowOutsideBoundary -layer 3 -rect 38.655 -0.150 38.673 13.650
createPhysicalPin wlb[75] -allowOutsideBoundary -layer 3 -rect 38.763 -0.150 38.781 13.650
createPhysicalPin wlb[76] -allowOutsideBoundary -layer 3 -rect 38.871 -0.150 38.889 13.650
createPhysicalPin wlb[77] -allowOutsideBoundary -layer 3 -rect 38.979 -0.150 38.997 13.650
createPhysicalPin wlb[78] -allowOutsideBoundary -layer 3 -rect 39.087 -0.150 39.105 13.650
createPhysicalPin wlb[79] -allowOutsideBoundary -layer 3 -rect 39.195 -0.150 39.213 13.650
createPhysicalPin wlb[80] -allowOutsideBoundary -layer 3 -rect 39.303 -0.150 39.321 13.650
createPhysicalPin wlb[81] -allowOutsideBoundary -layer 3 -rect 39.411 -0.150 39.429 13.650
createPhysicalPin wlb[82] -allowOutsideBoundary -layer 3 -rect 39.519 -0.150 39.537 13.650
createPhysicalPin wlb[83] -allowOutsideBoundary -layer 3 -rect 39.627 -0.150 39.645 13.650
createPhysicalPin wlb[84] -allowOutsideBoundary -layer 3 -rect 39.735 -0.150 39.753 13.650
createPhysicalPin wlb[85] -allowOutsideBoundary -layer 3 -rect 39.843 -0.150 39.861 13.650
createPhysicalPin wlb[86] -allowOutsideBoundary -layer 3 -rect 39.951 -0.150 39.969 13.650
createPhysicalPin wlb[87] -allowOutsideBoundary -layer 3 -rect 40.059 -0.150 40.077 13.650
createPhysicalPin wlb[88] -allowOutsideBoundary -layer 3 -rect 40.167 -0.150 40.185 13.650
createPhysicalPin wlb[89] -allowOutsideBoundary -layer 3 -rect 40.275 -0.150 40.293 13.650
createPhysicalPin wlb[90] -allowOutsideBoundary -layer 3 -rect 40.383 -0.150 40.401 13.650
createPhysicalPin wlb[91] -allowOutsideBoundary -layer 3 -rect 40.491 -0.150 40.509 13.650
createPhysicalPin wlb[92] -allowOutsideBoundary -layer 3 -rect 40.599 -0.150 40.617 13.650
createPhysicalPin wlb[93] -allowOutsideBoundary -layer 3 -rect 40.707 -0.150 40.725 13.650
createPhysicalPin wlb[94] -allowOutsideBoundary -layer 3 -rect 40.815 -0.150 40.833 13.650
createPhysicalPin wlb[95] -allowOutsideBoundary -layer 3 -rect 40.923 -0.150 40.941 13.650
createPhysicalPin wlb[96] -allowOutsideBoundary -layer 3 -rect 41.031 -0.150 41.049 13.650
createPhysicalPin wlb[97] -allowOutsideBoundary -layer 3 -rect 41.139 -0.150 41.157 13.650
createPhysicalPin wlb[98] -allowOutsideBoundary -layer 3 -rect 41.247 -0.150 41.265 13.650
createPhysicalPin wlb[99] -allowOutsideBoundary -layer 3 -rect 41.355 -0.150 41.373 13.650
createPhysicalPin wlb[100] -allowOutsideBoundary -layer 3 -rect 41.463 -0.150 41.481 13.650
createPhysicalPin wlb[101] -allowOutsideBoundary -layer 3 -rect 41.571 -0.150 41.589 13.650
createPhysicalPin wlb[102] -allowOutsideBoundary -layer 3 -rect 41.679 -0.150 41.697 13.650
createPhysicalPin wlb[103] -allowOutsideBoundary -layer 3 -rect 41.787 -0.150 41.805 13.650
createPhysicalPin wlb[104] -allowOutsideBoundary -layer 3 -rect 41.895 -0.150 41.913 13.650
createPhysicalPin wlb[105] -allowOutsideBoundary -layer 3 -rect 42.003 -0.150 42.021 13.650
createPhysicalPin wlb[106] -allowOutsideBoundary -layer 3 -rect 42.111 -0.150 42.129 13.650
createPhysicalPin wlb[107] -allowOutsideBoundary -layer 3 -rect 42.219 -0.150 42.237 13.650
createPhysicalPin wlb[108] -allowOutsideBoundary -layer 3 -rect 42.327 -0.150 42.345 13.650
createPhysicalPin wlb[109] -allowOutsideBoundary -layer 3 -rect 42.435 -0.150 42.453 13.650
createPhysicalPin wlb[110] -allowOutsideBoundary -layer 3 -rect 42.543 -0.150 42.561 13.650
createPhysicalPin wlb[111] -allowOutsideBoundary -layer 3 -rect 42.651 -0.150 42.669 13.650
createPhysicalPin wlb[112] -allowOutsideBoundary -layer 3 -rect 42.759 -0.150 42.777 13.650
createPhysicalPin wlb[113] -allowOutsideBoundary -layer 3 -rect 42.867 -0.150 42.885 13.650
createPhysicalPin wlb[114] -allowOutsideBoundary -layer 3 -rect 42.975 -0.150 42.993 13.650
createPhysicalPin wlb[115] -allowOutsideBoundary -layer 3 -rect 43.083 -0.150 43.101 13.650
createPhysicalPin wlb[116] -allowOutsideBoundary -layer 3 -rect 43.191 -0.150 43.209 13.650
createPhysicalPin wlb[117] -allowOutsideBoundary -layer 3 -rect 43.299 -0.150 43.317 13.650
createPhysicalPin wlb[118] -allowOutsideBoundary -layer 3 -rect 43.407 -0.150 43.425 13.650
createPhysicalPin wlb[119] -allowOutsideBoundary -layer 3 -rect 43.515 -0.150 43.533 13.650
createPhysicalPin wlb[120] -allowOutsideBoundary -layer 3 -rect 43.623 -0.150 43.641 13.650
createPhysicalPin wlb[121] -allowOutsideBoundary -layer 3 -rect 43.731 -0.150 43.749 13.650
createPhysicalPin wlb[122] -allowOutsideBoundary -layer 3 -rect 43.839 -0.150 43.857 13.650
createPhysicalPin wlb[123] -allowOutsideBoundary -layer 3 -rect 43.947 -0.150 43.965 13.650
createPhysicalPin wlb[124] -allowOutsideBoundary -layer 3 -rect 44.055 -0.150 44.073 13.650
createPhysicalPin wlb[125] -allowOutsideBoundary -layer 3 -rect 44.163 -0.150 44.181 13.650
createPhysicalPin wlb[126] -allowOutsideBoundary -layer 3 -rect 44.271 -0.150 44.289 13.650
createPhysicalPin wlb[127] -allowOutsideBoundary -layer 3 -rect 44.379 -0.150 44.397 13.650
createPhysicalPin wlb[128] -allowOutsideBoundary -layer 3 -rect 44.487 -0.150 44.505 13.650
createPhysicalPin wlb[129] -allowOutsideBoundary -layer 3 -rect 44.595 -0.150 44.613 13.650
createPhysicalPin wlb[130] -allowOutsideBoundary -layer 3 -rect 44.703 -0.150 44.721 13.650
createPhysicalPin wlb[131] -allowOutsideBoundary -layer 3 -rect 44.811 -0.150 44.829 13.650
createPhysicalPin wlb[132] -allowOutsideBoundary -layer 3 -rect 44.919 -0.150 44.937 13.650
createPhysicalPin wlb[133] -allowOutsideBoundary -layer 3 -rect 45.027 -0.150 45.045 13.650
createPhysicalPin wlb[134] -allowOutsideBoundary -layer 3 -rect 45.135 -0.150 45.153 13.650
createPhysicalPin wlb[135] -allowOutsideBoundary -layer 3 -rect 45.243 -0.150 45.261 13.650
createPhysicalPin wlb[136] -allowOutsideBoundary -layer 3 -rect 45.351 -0.150 45.369 13.650
createPhysicalPin wlb[137] -allowOutsideBoundary -layer 3 -rect 45.459 -0.150 45.477 13.650
createPhysicalPin wlb[138] -allowOutsideBoundary -layer 3 -rect 45.567 -0.150 45.585 13.650
createPhysicalPin wlb[139] -allowOutsideBoundary -layer 3 -rect 45.675 -0.150 45.693 13.650
createPhysicalPin wlb[140] -allowOutsideBoundary -layer 3 -rect 45.783 -0.150 45.801 13.650
createPhysicalPin wlb[141] -allowOutsideBoundary -layer 3 -rect 45.891 -0.150 45.909 13.650
createPhysicalPin wlb[142] -allowOutsideBoundary -layer 3 -rect 45.999 -0.150 46.017 13.650
createPhysicalPin wlb[143] -allowOutsideBoundary -layer 3 -rect 46.107 -0.150 46.125 13.650
createPhysicalPin wlb[144] -allowOutsideBoundary -layer 3 -rect 46.215 -0.150 46.233 13.650
createPhysicalPin wlb[145] -allowOutsideBoundary -layer 3 -rect 46.323 -0.150 46.341 13.650
createPhysicalPin wlb[146] -allowOutsideBoundary -layer 3 -rect 46.431 -0.150 46.449 13.650
createPhysicalPin wlb[147] -allowOutsideBoundary -layer 3 -rect 46.539 -0.150 46.557 13.650
createPhysicalPin wlb[148] -allowOutsideBoundary -layer 3 -rect 46.647 -0.150 46.665 13.650
createPhysicalPin wlb[149] -allowOutsideBoundary -layer 3 -rect 46.755 -0.150 46.773 13.650
createPhysicalPin wlb[150] -allowOutsideBoundary -layer 3 -rect 46.863 -0.150 46.881 13.650
createPhysicalPin wlb[151] -allowOutsideBoundary -layer 3 -rect 46.971 -0.150 46.989 13.650
createPhysicalPin wlb[152] -allowOutsideBoundary -layer 3 -rect 47.079 -0.150 47.097 13.650
createPhysicalPin wlb[153] -allowOutsideBoundary -layer 3 -rect 47.187 -0.150 47.205 13.650
createPhysicalPin wlb[154] -allowOutsideBoundary -layer 3 -rect 47.295 -0.150 47.313 13.650
createPhysicalPin wlb[155] -allowOutsideBoundary -layer 3 -rect 47.403 -0.150 47.421 13.650
createPhysicalPin wlb[156] -allowOutsideBoundary -layer 3 -rect 47.511 -0.150 47.529 13.650
createPhysicalPin wlb[157] -allowOutsideBoundary -layer 3 -rect 47.619 -0.150 47.637 13.650
createPhysicalPin wlb[158] -allowOutsideBoundary -layer 3 -rect 47.727 -0.150 47.745 13.650
createPhysicalPin wlb[159] -allowOutsideBoundary -layer 3 -rect 47.835 -0.150 47.853 13.650
createPhysicalPin wlb[160] -allowOutsideBoundary -layer 3 -rect 47.943 -0.150 47.961 13.650
createPhysicalPin wlb[161] -allowOutsideBoundary -layer 3 -rect 48.051 -0.150 48.069 13.650
createPhysicalPin wlb[162] -allowOutsideBoundary -layer 3 -rect 48.159 -0.150 48.177 13.650
createPhysicalPin wlb[163] -allowOutsideBoundary -layer 3 -rect 48.267 -0.150 48.285 13.650
createPhysicalPin wlb[164] -allowOutsideBoundary -layer 3 -rect 48.375 -0.150 48.393 13.650
createPhysicalPin wlb[165] -allowOutsideBoundary -layer 3 -rect 48.483 -0.150 48.501 13.650
createPhysicalPin wlb[166] -allowOutsideBoundary -layer 3 -rect 48.591 -0.150 48.609 13.650
createPhysicalPin wlb[167] -allowOutsideBoundary -layer 3 -rect 48.699 -0.150 48.717 13.650
createPhysicalPin wlb[168] -allowOutsideBoundary -layer 3 -rect 48.807 -0.150 48.825 13.650
createPhysicalPin wlb[169] -allowOutsideBoundary -layer 3 -rect 48.915 -0.150 48.933 13.650
createPhysicalPin wlb[170] -allowOutsideBoundary -layer 3 -rect 49.023 -0.150 49.041 13.650
createPhysicalPin wlb[171] -allowOutsideBoundary -layer 3 -rect 49.131 -0.150 49.149 13.650
createPhysicalPin wlb[172] -allowOutsideBoundary -layer 3 -rect 49.239 -0.150 49.257 13.650
createPhysicalPin wlb[173] -allowOutsideBoundary -layer 3 -rect 49.347 -0.150 49.365 13.650
createPhysicalPin wlb[174] -allowOutsideBoundary -layer 3 -rect 49.455 -0.150 49.473 13.650
createPhysicalPin wlb[175] -allowOutsideBoundary -layer 3 -rect 49.563 -0.150 49.581 13.650
createPhysicalPin wlb[176] -allowOutsideBoundary -layer 3 -rect 49.671 -0.150 49.689 13.650
createPhysicalPin wlb[177] -allowOutsideBoundary -layer 3 -rect 49.779 -0.150 49.797 13.650
createPhysicalPin wlb[178] -allowOutsideBoundary -layer 3 -rect 49.887 -0.150 49.905 13.650
createPhysicalPin wlb[179] -allowOutsideBoundary -layer 3 -rect 49.995 -0.150 50.013 13.650
createPhysicalPin wlb[180] -allowOutsideBoundary -layer 3 -rect 50.103 -0.150 50.121 13.650
createPhysicalPin wlb[181] -allowOutsideBoundary -layer 3 -rect 50.211 -0.150 50.229 13.650
createPhysicalPin wlb[182] -allowOutsideBoundary -layer 3 -rect 50.319 -0.150 50.337 13.650
createPhysicalPin wlb[183] -allowOutsideBoundary -layer 3 -rect 50.427 -0.150 50.445 13.650
createPhysicalPin wlb[184] -allowOutsideBoundary -layer 3 -rect 50.535 -0.150 50.553 13.650
createPhysicalPin wlb[185] -allowOutsideBoundary -layer 3 -rect 50.643 -0.150 50.661 13.650
createPhysicalPin wlb[186] -allowOutsideBoundary -layer 3 -rect 50.751 -0.150 50.769 13.650
createPhysicalPin wlb[187] -allowOutsideBoundary -layer 3 -rect 50.859 -0.150 50.877 13.650
createPhysicalPin wlb[188] -allowOutsideBoundary -layer 3 -rect 50.967 -0.150 50.985 13.650
createPhysicalPin wlb[189] -allowOutsideBoundary -layer 3 -rect 51.075 -0.150 51.093 13.650
createPhysicalPin wlb[190] -allowOutsideBoundary -layer 3 -rect 51.183 -0.150 51.201 13.650
createPhysicalPin wlb[191] -allowOutsideBoundary -layer 3 -rect 51.291 -0.150 51.309 13.650
createPhysicalPin wlb[192] -allowOutsideBoundary -layer 3 -rect 51.399 -0.150 51.417 13.650
createPhysicalPin wlb[193] -allowOutsideBoundary -layer 3 -rect 51.507 -0.150 51.525 13.650
createPhysicalPin wlb[194] -allowOutsideBoundary -layer 3 -rect 51.615 -0.150 51.633 13.650
createPhysicalPin wlb[195] -allowOutsideBoundary -layer 3 -rect 51.723 -0.150 51.741 13.650
createPhysicalPin wlb[196] -allowOutsideBoundary -layer 3 -rect 51.831 -0.150 51.849 13.650
createPhysicalPin wlb[197] -allowOutsideBoundary -layer 3 -rect 51.939 -0.150 51.957 13.650
createPhysicalPin wlb[198] -allowOutsideBoundary -layer 3 -rect 52.047 -0.150 52.065 13.650
createPhysicalPin wlb[199] -allowOutsideBoundary -layer 3 -rect 52.155 -0.150 52.173 13.650
createPhysicalPin wlb[200] -allowOutsideBoundary -layer 3 -rect 52.263 -0.150 52.281 13.650
createPhysicalPin wlb[201] -allowOutsideBoundary -layer 3 -rect 52.371 -0.150 52.389 13.650
createPhysicalPin wlb[202] -allowOutsideBoundary -layer 3 -rect 52.479 -0.150 52.497 13.650
createPhysicalPin wlb[203] -allowOutsideBoundary -layer 3 -rect 52.587 -0.150 52.605 13.650
createPhysicalPin wlb[204] -allowOutsideBoundary -layer 3 -rect 52.695 -0.150 52.713 13.650
createPhysicalPin wlb[205] -allowOutsideBoundary -layer 3 -rect 52.803 -0.150 52.821 13.650
createPhysicalPin wlb[206] -allowOutsideBoundary -layer 3 -rect 52.911 -0.150 52.929 13.650
createPhysicalPin wlb[207] -allowOutsideBoundary -layer 3 -rect 53.019 -0.150 53.037 13.650
createPhysicalPin wlb[208] -allowOutsideBoundary -layer 3 -rect 53.127 -0.150 53.145 13.650
createPhysicalPin wlb[209] -allowOutsideBoundary -layer 3 -rect 53.235 -0.150 53.253 13.650
createPhysicalPin wlb[210] -allowOutsideBoundary -layer 3 -rect 53.343 -0.150 53.361 13.650
createPhysicalPin wlb[211] -allowOutsideBoundary -layer 3 -rect 53.451 -0.150 53.469 13.650
createPhysicalPin wlb[212] -allowOutsideBoundary -layer 3 -rect 53.559 -0.150 53.577 13.650
createPhysicalPin wlb[213] -allowOutsideBoundary -layer 3 -rect 53.667 -0.150 53.685 13.650
createPhysicalPin wlb[214] -allowOutsideBoundary -layer 3 -rect 53.775 -0.150 53.793 13.650
createPhysicalPin wlb[215] -allowOutsideBoundary -layer 3 -rect 53.883 -0.150 53.901 13.650
createPhysicalPin wlb[216] -allowOutsideBoundary -layer 3 -rect 53.991 -0.150 54.009 13.650
createPhysicalPin wlb[217] -allowOutsideBoundary -layer 3 -rect 54.099 -0.150 54.117 13.650
createPhysicalPin wlb[218] -allowOutsideBoundary -layer 3 -rect 54.207 -0.150 54.225 13.650
createPhysicalPin wlb[219] -allowOutsideBoundary -layer 3 -rect 54.315 -0.150 54.333 13.650
createPhysicalPin wlb[220] -allowOutsideBoundary -layer 3 -rect 54.423 -0.150 54.441 13.650
createPhysicalPin wlb[221] -allowOutsideBoundary -layer 3 -rect 54.531 -0.150 54.549 13.650
createPhysicalPin wlb[222] -allowOutsideBoundary -layer 3 -rect 54.639 -0.150 54.657 13.650
createPhysicalPin wlb[223] -allowOutsideBoundary -layer 3 -rect 54.747 -0.150 54.765 13.650
createPhysicalPin wlb[224] -allowOutsideBoundary -layer 3 -rect 54.855 -0.150 54.873 13.650
createPhysicalPin wlb[225] -allowOutsideBoundary -layer 3 -rect 54.963 -0.150 54.981 13.650
createPhysicalPin wlb[226] -allowOutsideBoundary -layer 3 -rect 55.071 -0.150 55.089 13.650
createPhysicalPin wlb[227] -allowOutsideBoundary -layer 3 -rect 55.179 -0.150 55.197 13.650
createPhysicalPin wlb[228] -allowOutsideBoundary -layer 3 -rect 55.287 -0.150 55.305 13.650
createPhysicalPin wlb[229] -allowOutsideBoundary -layer 3 -rect 55.395 -0.150 55.413 13.650
createPhysicalPin wlb[230] -allowOutsideBoundary -layer 3 -rect 55.503 -0.150 55.521 13.650
createPhysicalPin wlb[231] -allowOutsideBoundary -layer 3 -rect 55.611 -0.150 55.629 13.650
createPhysicalPin wlb[232] -allowOutsideBoundary -layer 3 -rect 55.719 -0.150 55.737 13.650
createPhysicalPin wlb[233] -allowOutsideBoundary -layer 3 -rect 55.827 -0.150 55.845 13.650
createPhysicalPin wlb[234] -allowOutsideBoundary -layer 3 -rect 55.935 -0.150 55.953 13.650
createPhysicalPin wlb[235] -allowOutsideBoundary -layer 3 -rect 56.043 -0.150 56.061 13.650
createPhysicalPin wlb[236] -allowOutsideBoundary -layer 3 -rect 56.151 -0.150 56.169 13.650
createPhysicalPin wlb[237] -allowOutsideBoundary -layer 3 -rect 56.259 -0.150 56.277 13.650
createPhysicalPin wlb[238] -allowOutsideBoundary -layer 3 -rect 56.367 -0.150 56.385 13.650
createPhysicalPin wlb[239] -allowOutsideBoundary -layer 3 -rect 56.475 -0.150 56.493 13.650
createPhysicalPin wlb[240] -allowOutsideBoundary -layer 3 -rect 56.583 -0.150 56.601 13.650
createPhysicalPin wlb[241] -allowOutsideBoundary -layer 3 -rect 56.691 -0.150 56.709 13.650
createPhysicalPin wlb[242] -allowOutsideBoundary -layer 3 -rect 56.799 -0.150 56.817 13.650
createPhysicalPin wlb[243] -allowOutsideBoundary -layer 3 -rect 56.907 -0.150 56.925 13.650
createPhysicalPin wlb[244] -allowOutsideBoundary -layer 3 -rect 57.015 -0.150 57.033 13.650
createPhysicalPin wlb[245] -allowOutsideBoundary -layer 3 -rect 57.123 -0.150 57.141 13.650
createPhysicalPin wlb[246] -allowOutsideBoundary -layer 3 -rect 57.231 -0.150 57.249 13.650
createPhysicalPin wlb[247] -allowOutsideBoundary -layer 3 -rect 57.339 -0.150 57.357 13.650
createPhysicalPin wlb[248] -allowOutsideBoundary -layer 3 -rect 57.447 -0.150 57.465 13.650
createPhysicalPin wlb[249] -allowOutsideBoundary -layer 3 -rect 57.555 -0.150 57.573 13.650
createPhysicalPin wlb[250] -allowOutsideBoundary -layer 3 -rect 57.663 -0.150 57.681 13.650
createPhysicalPin wlb[251] -allowOutsideBoundary -layer 3 -rect 57.771 -0.150 57.789 13.650
createPhysicalPin wlb[252] -allowOutsideBoundary -layer 3 -rect 57.879 -0.150 57.897 13.650
createPhysicalPin wlb[253] -allowOutsideBoundary -layer 3 -rect 57.987 -0.150 58.005 13.650
createPhysicalPin wlb[254] -allowOutsideBoundary -layer 3 -rect 58.095 -0.150 58.113 13.650
createPhysicalPin wlb[255] -allowOutsideBoundary -layer 3 -rect 58.203 -0.150 58.221 13.650

# Power pins
createPGPin VDD -geom M3 0.063 -0.150 0.081 13.650
add_shape -net VDD -layer M3 -rect {0.063 -0.150 0.081 13.650} -shape STRIPE
add_shape -net VDD -layer M3 -rect {27.909 -0.150 27.927 13.650} -shape STRIPE
add_shape -net VDD -layer M3 -rect {28.557 -0.150 28.647 13.650} -shape STRIPE
add_shape -net VDD -layer M3 -rect {30.501 -0.150 30.519 13.650} -shape STRIPE
add_shape -net VDD -layer M3 -rect {58.347 -0.150 58.365 13.650} -shape STRIPE

createPGPin VSS -geom M3 0.099 -0.150 0.117 13.650
add_shape -net VSS -layer M3 -rect {0.099 -0.150 0.117 13.650} -shape STRIPE
add_shape -net VSS -layer M3 -rect {27.855 -0.150 27.873 13.650} -shape STRIPE
add_shape -net VSS -layer M3 -rect {28.701 -0.150 28.719 13.650} -shape STRIPE
add_shape -net VSS -layer M3 -rect {29.097 -0.150 29.123 13.650} -shape STRIPE
add_shape -net VSS -layer M3 -rect {30.555 -0.150 30.573 13.650} -shape STRIPE
add_shape -net VSS -layer M3 -rect {58.311 -0.150 58.329 13.650} -shape STRIPE

# Define V2 vias for different stripe widths
add_via_definition -name V2_W18 -cut_layer V2 -cut_rects {{-0.009 -0.009 0.009 0.009}} -bottom_layer M2 -bottom_rects {{-0.014 -0.009 0.014 0.009}} -top_layer M3 -top_rects {{-0.009 -0.009 0.009 0.009}}
add_via_definition -name V2_W90 -cut_layer V2 -cut_rects {{-0.045 -0.009 0.045 0.009}} -bottom_layer M2 -bottom_rects {{-0.050 -0.009 0.050 0.009}} -top_layer M3 -top_rects {{-0.045 -0.009 0.045 0.009}}
add_via_definition -name V2_W26 -cut_layer V2 -cut_rects {{-0.013 -0.009 0.013 0.009}} -bottom_layer M2 -bottom_rects {{-0.018 -0.009 0.018 0.009}} -top_layer M3 -top_rects {{-0.013 -0.009 0.013 0.009}}

# V2 vias on power stripes
add_via -net VDD -pt {0.072 0.000} -via V2_W18
add_via -net VDD -pt {0.072 0.540} -via V2_W18
add_via -net VDD -pt {0.072 1.080} -via V2_W18
add_via -net VDD -pt {0.072 1.620} -via V2_W18
add_via -net VDD -pt {0.072 2.160} -via V2_W18
add_via -net VDD -pt {0.072 2.700} -via V2_W18
add_via -net VDD -pt {0.072 3.240} -via V2_W18
add_via -net VDD -pt {0.072 3.780} -via V2_W18
add_via -net VDD -pt {0.072 4.320} -via V2_W18
add_via -net VDD -pt {0.072 4.860} -via V2_W18
add_via -net VDD -pt {0.072 5.400} -via V2_W18
add_via -net VDD -pt {0.072 5.940} -via V2_W18
add_via -net VDD -pt {0.072 6.480} -via V2_W18
add_via -net VDD -pt {0.072 7.020} -via V2_W18
add_via -net VDD -pt {0.072 7.560} -via V2_W18
add_via -net VDD -pt {0.072 8.100} -via V2_W18
add_via -net VDD -pt {0.072 8.640} -via V2_W18
add_via -net VDD -pt {0.072 9.180} -via V2_W18
add_via -net VDD -pt {0.072 9.720} -via V2_W18
add_via -net VDD -pt {0.072 10.260} -via V2_W18
add_via -net VDD -pt {0.072 10.800} -via V2_W18
add_via -net VDD -pt {0.072 11.340} -via V2_W18
add_via -net VDD -pt {0.072 11.880} -via V2_W18
add_via -net VDD -pt {0.072 12.420} -via V2_W18
add_via -net VDD -pt {0.072 12.960} -via V2_W18
add_via -net VDD -pt {0.072 13.500} -via V2_W18
add_via -net VDD -pt {27.918 0.000} -via V2_W18
add_via -net VDD -pt {27.918 0.540} -via V2_W18
add_via -net VDD -pt {27.918 1.080} -via V2_W18
add_via -net VDD -pt {27.918 1.620} -via V2_W18
add_via -net VDD -pt {27.918 2.160} -via V2_W18
add_via -net VDD -pt {27.918 2.700} -via V2_W18
add_via -net VDD -pt {27.918 3.240} -via V2_W18
add_via -net VDD -pt {27.918 3.780} -via V2_W18
add_via -net VDD -pt {27.918 4.320} -via V2_W18
add_via -net VDD -pt {27.918 4.860} -via V2_W18
add_via -net VDD -pt {27.918 5.400} -via V2_W18
add_via -net VDD -pt {27.918 5.940} -via V2_W18
add_via -net VDD -pt {27.918 6.480} -via V2_W18
add_via -net VDD -pt {27.918 7.020} -via V2_W18
add_via -net VDD -pt {27.918 7.560} -via V2_W18
add_via -net VDD -pt {27.918 8.100} -via V2_W18
add_via -net VDD -pt {27.918 8.640} -via V2_W18
add_via -net VDD -pt {27.918 9.180} -via V2_W18
add_via -net VDD -pt {27.918 9.720} -via V2_W18
add_via -net VDD -pt {27.918 10.260} -via V2_W18
add_via -net VDD -pt {27.918 10.800} -via V2_W18
add_via -net VDD -pt {27.918 11.340} -via V2_W18
add_via -net VDD -pt {27.918 11.880} -via V2_W18
add_via -net VDD -pt {27.918 12.420} -via V2_W18
add_via -net VDD -pt {27.918 12.960} -via V2_W18
add_via -net VDD -pt {27.918 13.500} -via V2_W18
add_via -net VDD -pt {28.602 0.000} -via V2_W90
add_via -net VDD -pt {28.602 0.540} -via V2_W90
add_via -net VDD -pt {28.602 1.080} -via V2_W90
add_via -net VDD -pt {28.602 1.620} -via V2_W90
add_via -net VDD -pt {28.602 2.160} -via V2_W90
add_via -net VDD -pt {28.602 2.700} -via V2_W90
add_via -net VDD -pt {28.602 3.240} -via V2_W90
add_via -net VDD -pt {28.602 3.780} -via V2_W90
add_via -net VDD -pt {28.602 4.320} -via V2_W90
add_via -net VDD -pt {28.602 4.860} -via V2_W90
add_via -net VDD -pt {28.602 5.400} -via V2_W90
add_via -net VDD -pt {28.602 5.940} -via V2_W90
add_via -net VDD -pt {28.602 6.480} -via V2_W90
add_via -net VDD -pt {28.602 7.020} -via V2_W90
add_via -net VDD -pt {28.602 7.560} -via V2_W90
add_via -net VDD -pt {28.602 8.100} -via V2_W90
add_via -net VDD -pt {28.602 8.640} -via V2_W90
add_via -net VDD -pt {28.602 9.180} -via V2_W90
add_via -net VDD -pt {28.602 9.720} -via V2_W90
add_via -net VDD -pt {28.602 10.260} -via V2_W90
add_via -net VDD -pt {28.602 10.800} -via V2_W90
add_via -net VDD -pt {28.602 11.340} -via V2_W90
add_via -net VDD -pt {28.602 11.880} -via V2_W90
add_via -net VDD -pt {28.602 12.420} -via V2_W90
add_via -net VDD -pt {28.602 12.960} -via V2_W90
add_via -net VDD -pt {28.602 13.500} -via V2_W90
add_via -net VDD -pt {30.510 0.000} -via V2_W18
add_via -net VDD -pt {30.510 0.540} -via V2_W18
add_via -net VDD -pt {30.510 1.080} -via V2_W18
add_via -net VDD -pt {30.510 1.620} -via V2_W18
add_via -net VDD -pt {30.510 2.160} -via V2_W18
add_via -net VDD -pt {30.510 2.700} -via V2_W18
add_via -net VDD -pt {30.510 3.240} -via V2_W18
add_via -net VDD -pt {30.510 3.780} -via V2_W18
add_via -net VDD -pt {30.510 4.320} -via V2_W18
add_via -net VDD -pt {30.510 4.860} -via V2_W18
add_via -net VDD -pt {30.510 5.400} -via V2_W18
add_via -net VDD -pt {30.510 5.940} -via V2_W18
add_via -net VDD -pt {30.510 6.480} -via V2_W18
add_via -net VDD -pt {30.510 7.020} -via V2_W18
add_via -net VDD -pt {30.510 7.560} -via V2_W18
add_via -net VDD -pt {30.510 8.100} -via V2_W18
add_via -net VDD -pt {30.510 8.640} -via V2_W18
add_via -net VDD -pt {30.510 9.180} -via V2_W18
add_via -net VDD -pt {30.510 9.720} -via V2_W18
add_via -net VDD -pt {30.510 10.260} -via V2_W18
add_via -net VDD -pt {30.510 10.800} -via V2_W18
add_via -net VDD -pt {30.510 11.340} -via V2_W18
add_via -net VDD -pt {30.510 11.880} -via V2_W18
add_via -net VDD -pt {30.510 12.420} -via V2_W18
add_via -net VDD -pt {30.510 12.960} -via V2_W18
add_via -net VDD -pt {30.510 13.500} -via V2_W18
add_via -net VDD -pt {58.356 0.000} -via V2_W18
add_via -net VDD -pt {58.356 0.540} -via V2_W18
add_via -net VDD -pt {58.356 1.080} -via V2_W18
add_via -net VDD -pt {58.356 1.620} -via V2_W18
add_via -net VDD -pt {58.356 2.160} -via V2_W18
add_via -net VDD -pt {58.356 2.700} -via V2_W18
add_via -net VDD -pt {58.356 3.240} -via V2_W18
add_via -net VDD -pt {58.356 3.780} -via V2_W18
add_via -net VDD -pt {58.356 4.320} -via V2_W18
add_via -net VDD -pt {58.356 4.860} -via V2_W18
add_via -net VDD -pt {58.356 5.400} -via V2_W18
add_via -net VDD -pt {58.356 5.940} -via V2_W18
add_via -net VDD -pt {58.356 6.480} -via V2_W18
add_via -net VDD -pt {58.356 7.020} -via V2_W18
add_via -net VDD -pt {58.356 7.560} -via V2_W18
add_via -net VDD -pt {58.356 8.100} -via V2_W18
add_via -net VDD -pt {58.356 8.640} -via V2_W18
add_via -net VDD -pt {58.356 9.180} -via V2_W18
add_via -net VDD -pt {58.356 9.720} -via V2_W18
add_via -net VDD -pt {58.356 10.260} -via V2_W18
add_via -net VDD -pt {58.356 10.800} -via V2_W18
add_via -net VDD -pt {58.356 11.340} -via V2_W18
add_via -net VDD -pt {58.356 11.880} -via V2_W18
add_via -net VDD -pt {58.356 12.420} -via V2_W18
add_via -net VDD -pt {58.356 12.960} -via V2_W18
add_via -net VDD -pt {58.356 13.500} -via V2_W18
add_via -net VSS -pt {0.108 0.270} -via V2_W18
add_via -net VSS -pt {0.108 0.810} -via V2_W18
add_via -net VSS -pt {0.108 1.350} -via V2_W18
add_via -net VSS -pt {0.108 1.890} -via V2_W18
add_via -net VSS -pt {0.108 2.430} -via V2_W18
add_via -net VSS -pt {0.108 2.970} -via V2_W18
add_via -net VSS -pt {0.108 3.510} -via V2_W18
add_via -net VSS -pt {0.108 4.050} -via V2_W18
add_via -net VSS -pt {0.108 4.590} -via V2_W18
add_via -net VSS -pt {0.108 5.130} -via V2_W18
add_via -net VSS -pt {0.108 5.670} -via V2_W18
add_via -net VSS -pt {0.108 6.210} -via V2_W18
add_via -net VSS -pt {0.108 6.750} -via V2_W18
add_via -net VSS -pt {0.108 7.290} -via V2_W18
add_via -net VSS -pt {0.108 7.830} -via V2_W18
add_via -net VSS -pt {0.108 8.370} -via V2_W18
add_via -net VSS -pt {0.108 8.910} -via V2_W18
add_via -net VSS -pt {0.108 9.450} -via V2_W18
add_via -net VSS -pt {0.108 9.990} -via V2_W18
add_via -net VSS -pt {0.108 10.530} -via V2_W18
add_via -net VSS -pt {0.108 11.070} -via V2_W18
add_via -net VSS -pt {0.108 11.610} -via V2_W18
add_via -net VSS -pt {0.108 12.150} -via V2_W18
add_via -net VSS -pt {0.108 12.690} -via V2_W18
add_via -net VSS -pt {0.108 13.230} -via V2_W18
add_via -net VSS -pt {27.864 0.270} -via V2_W18
add_via -net VSS -pt {27.864 0.810} -via V2_W18
add_via -net VSS -pt {27.864 1.350} -via V2_W18
add_via -net VSS -pt {27.864 1.890} -via V2_W18
add_via -net VSS -pt {27.864 2.430} -via V2_W18
add_via -net VSS -pt {27.864 2.970} -via V2_W18
add_via -net VSS -pt {27.864 3.510} -via V2_W18
add_via -net VSS -pt {27.864 4.050} -via V2_W18
add_via -net VSS -pt {27.864 4.590} -via V2_W18
add_via -net VSS -pt {27.864 5.130} -via V2_W18
add_via -net VSS -pt {27.864 5.670} -via V2_W18
add_via -net VSS -pt {27.864 6.210} -via V2_W18
add_via -net VSS -pt {27.864 6.750} -via V2_W18
add_via -net VSS -pt {27.864 7.290} -via V2_W18
add_via -net VSS -pt {27.864 7.830} -via V2_W18
add_via -net VSS -pt {27.864 8.370} -via V2_W18
add_via -net VSS -pt {27.864 8.910} -via V2_W18
add_via -net VSS -pt {27.864 9.450} -via V2_W18
add_via -net VSS -pt {27.864 9.990} -via V2_W18
add_via -net VSS -pt {27.864 10.530} -via V2_W18
add_via -net VSS -pt {27.864 11.070} -via V2_W18
add_via -net VSS -pt {27.864 11.610} -via V2_W18
add_via -net VSS -pt {27.864 12.150} -via V2_W18
add_via -net VSS -pt {27.864 12.690} -via V2_W18
add_via -net VSS -pt {27.864 13.230} -via V2_W18
add_via -net VSS -pt {28.710 0.270} -via V2_W18
add_via -net VSS -pt {28.710 0.810} -via V2_W18
add_via -net VSS -pt {28.710 1.350} -via V2_W18
add_via -net VSS -pt {28.710 1.890} -via V2_W18
add_via -net VSS -pt {28.710 2.430} -via V2_W18
add_via -net VSS -pt {28.710 2.970} -via V2_W18
add_via -net VSS -pt {28.710 3.510} -via V2_W18
add_via -net VSS -pt {28.710 4.050} -via V2_W18
add_via -net VSS -pt {28.710 4.590} -via V2_W18
add_via -net VSS -pt {28.710 5.130} -via V2_W18
add_via -net VSS -pt {28.710 5.670} -via V2_W18
add_via -net VSS -pt {28.710 6.210} -via V2_W18
add_via -net VSS -pt {28.710 6.750} -via V2_W18
add_via -net VSS -pt {28.710 7.290} -via V2_W18
add_via -net VSS -pt {28.710 7.830} -via V2_W18
add_via -net VSS -pt {28.710 8.370} -via V2_W18
add_via -net VSS -pt {28.710 8.910} -via V2_W18
add_via -net VSS -pt {28.710 9.450} -via V2_W18
add_via -net VSS -pt {28.710 9.990} -via V2_W18
add_via -net VSS -pt {28.710 10.530} -via V2_W18
add_via -net VSS -pt {28.710 11.070} -via V2_W18
add_via -net VSS -pt {28.710 11.610} -via V2_W18
add_via -net VSS -pt {28.710 12.150} -via V2_W18
add_via -net VSS -pt {28.710 12.690} -via V2_W18
add_via -net VSS -pt {28.710 13.230} -via V2_W18
add_via -net VSS -pt {29.110 0.270} -via V2_W26
add_via -net VSS -pt {29.110 0.810} -via V2_W26
add_via -net VSS -pt {29.110 1.350} -via V2_W26
add_via -net VSS -pt {29.110 1.890} -via V2_W26
add_via -net VSS -pt {29.110 2.430} -via V2_W26
add_via -net VSS -pt {29.110 2.970} -via V2_W26
add_via -net VSS -pt {29.110 3.510} -via V2_W26
add_via -net VSS -pt {29.110 4.050} -via V2_W26
add_via -net VSS -pt {29.110 4.590} -via V2_W26
add_via -net VSS -pt {29.110 5.130} -via V2_W26
add_via -net VSS -pt {29.110 5.670} -via V2_W26
add_via -net VSS -pt {29.110 6.210} -via V2_W26
add_via -net VSS -pt {29.110 6.750} -via V2_W26
add_via -net VSS -pt {29.110 7.290} -via V2_W26
add_via -net VSS -pt {29.110 7.830} -via V2_W26
add_via -net VSS -pt {29.110 8.370} -via V2_W26
add_via -net VSS -pt {29.110 8.910} -via V2_W26
add_via -net VSS -pt {29.110 9.450} -via V2_W26
add_via -net VSS -pt {29.110 9.990} -via V2_W26
add_via -net VSS -pt {29.110 10.530} -via V2_W26
add_via -net VSS -pt {29.110 11.070} -via V2_W26
add_via -net VSS -pt {29.110 11.610} -via V2_W26
add_via -net VSS -pt {29.110 12.150} -via V2_W26
add_via -net VSS -pt {29.110 12.690} -via V2_W26
add_via -net VSS -pt {29.110 13.230} -via V2_W26
add_via -net VSS -pt {30.564 0.270} -via V2_W18
add_via -net VSS -pt {30.564 0.810} -via V2_W18
add_via -net VSS -pt {30.564 1.350} -via V2_W18
add_via -net VSS -pt {30.564 1.890} -via V2_W18
add_via -net VSS -pt {30.564 2.430} -via V2_W18
add_via -net VSS -pt {30.564 2.970} -via V2_W18
add_via -net VSS -pt {30.564 3.510} -via V2_W18
add_via -net VSS -pt {30.564 4.050} -via V2_W18
add_via -net VSS -pt {30.564 4.590} -via V2_W18
add_via -net VSS -pt {30.564 5.130} -via V2_W18
add_via -net VSS -pt {30.564 5.670} -via V2_W18
add_via -net VSS -pt {30.564 6.210} -via V2_W18
add_via -net VSS -pt {30.564 6.750} -via V2_W18
add_via -net VSS -pt {30.564 7.290} -via V2_W18
add_via -net VSS -pt {30.564 7.830} -via V2_W18
add_via -net VSS -pt {30.564 8.370} -via V2_W18
add_via -net VSS -pt {30.564 8.910} -via V2_W18
add_via -net VSS -pt {30.564 9.450} -via V2_W18
add_via -net VSS -pt {30.564 9.990} -via V2_W18
add_via -net VSS -pt {30.564 10.530} -via V2_W18
add_via -net VSS -pt {30.564 11.070} -via V2_W18
add_via -net VSS -pt {30.564 11.610} -via V2_W18
add_via -net VSS -pt {30.564 12.150} -via V2_W18
add_via -net VSS -pt {30.564 12.690} -via V2_W18
add_via -net VSS -pt {30.564 13.230} -via V2_W18
add_via -net VSS -pt {58.320 0.270} -via V2_W18
add_via -net VSS -pt {58.320 0.810} -via V2_W18
add_via -net VSS -pt {58.320 1.350} -via V2_W18
add_via -net VSS -pt {58.320 1.890} -via V2_W18
add_via -net VSS -pt {58.320 2.430} -via V2_W18
add_via -net VSS -pt {58.320 2.970} -via V2_W18
add_via -net VSS -pt {58.320 3.510} -via V2_W18
add_via -net VSS -pt {58.320 4.050} -via V2_W18
add_via -net VSS -pt {58.320 4.590} -via V2_W18
add_via -net VSS -pt {58.320 5.130} -via V2_W18
add_via -net VSS -pt {58.320 5.670} -via V2_W18
add_via -net VSS -pt {58.320 6.210} -via V2_W18
add_via -net VSS -pt {58.320 6.750} -via V2_W18
add_via -net VSS -pt {58.320 7.290} -via V2_W18
add_via -net VSS -pt {58.320 7.830} -via V2_W18
add_via -net VSS -pt {58.320 8.370} -via V2_W18
add_via -net VSS -pt {58.320 8.910} -via V2_W18
add_via -net VSS -pt {58.320 9.450} -via V2_W18
add_via -net VSS -pt {58.320 9.990} -via V2_W18
add_via -net VSS -pt {58.320 10.530} -via V2_W18
add_via -net VSS -pt {58.320 11.070} -via V2_W18
add_via -net VSS -pt {58.320 11.610} -via V2_W18
add_via -net VSS -pt {58.320 12.150} -via V2_W18
add_via -net VSS -pt {58.320 12.690} -via V2_W18
add_via -net VSS -pt {58.320 13.230} -via V2_W18

setAnalysisMode -analysisType onChipVariation -cppr both

place_design
set_interactive_constraint_modes [all_constraint_modes]
set_sense -stop_propagation [get_pins u_phase_*/A]
set_interactive_constraint_modes {}
create_ccopt_clock_tree_spec
ccopt_design -cts
timeDesign -postCTS
optDesign -postCTS
sroute -connect corePin
routeDesign

addFiller -cell {DECAPx10_ASAP7_75t_R  } -prefix FILLER_DECAP_
addFiller -cell {DECAPx6_ASAP7_75t_R   } -prefix FILLER_DECAP_
addFiller -cell {DECAPx4_ASAP7_75t_R  } -prefix FILLER_DECAP_
addFiller -cell {TAPCELL_ASAP7_75t_R } -prefix FILLER_TAP_
addFiller -cell {FILLER_ASAP7_75t_R FILLERxp5_ASAP7_75t_R } -prefix FILLER_

streamOut ctrl_decode.gds -mapFile /home/user1/Desktop/OpenFinRAM/build/tech/TechLib/asap7_fromAPR.layermap -libName DesignLib -merge { /home/user1/Desktop/OpenFinRAM/build/tech/gds/asap7sc7p5t_28_R_220121a.gds } -uniquifyCellNames -dieAreaAsBoundary -units 4000 -mode ALL
saveNetlist netlist_for_lvs.v -phys -excludeCellInst {FILLERxp5_ASAP7_75t_R FILLER_ASAP7_75t_R TAPCELL_ASAP7_75t_R TAPCELL_WITH_FILLER_ASAP7_75t_R} -excludeLeafCell

exit
