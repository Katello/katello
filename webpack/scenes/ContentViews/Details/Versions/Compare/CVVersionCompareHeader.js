import React from 'react';
import PropTypes from 'prop-types';
import { translate as __ } from 'foremanReact/common/I18n';
import { useSelector } from 'react-redux';
import {
  Grid,
  GridItem,
  Content,
  ContentVariants,
  Flex,
  FlexItem,
} from '@patternfly/react-core';
import { SimpleSelect } from '@patternfly/react-templates';
import { selectCVDetails } from '../../ContentViewDetailSelectors';
import { HelpToolTip } from '../../../Create/ContentViewFormComponents';
import { CV_VERSION_COMPARE_VIEW_BY_OPTIONS } from '../../../ContentViewsConstants';

const CVVersionCompareHeader = ({
  versionOne, versionTwo, cvId, setVersionOne, setVersionTwo, selectedViewBy, setSelectedViewBy,
}) => {
  const toolTipContent = 'Compare the content of any two versions of this content view.';
  const response = useSelector(state => selectCVDetails(state, cvId));
  const { versions } = response;
  const filteredVersionsFirstSelect = versions?.filter(result =>
    Number(result.version) !== Number(versionTwo));
  const filteredVersionsSecondSelect = versions?.filter(result =>
    Number(result.version) !== Number(versionOne));

  const versionOptions = (filteredVersions, selectedVersion) =>
    (filteredVersions ?? []).map(({ version }) => ({
      value: version, content: `${__('Version ')}${version}`, selected: version === selectedVersion,
    }));
  const viewByOptions = CV_VERSION_COMPARE_VIEW_BY_OPTIONS.map(option => ({
    value: option,
    content: __(`${option}`),
    'aria-label': `View by ${option}`,
    selected: option === selectedViewBy,
  }));
  return (
    <Grid hasGutter style={{ margin: '0 24px' }}>
      <GridItem span={12} style={{ display: 'flex' }}>
        <Content ouiaId="cv-version-compare-button" component={ContentVariants.h2}>{__('Compare')}</Content>
        <HelpToolTip className="cvv-spaced-tooltip" tooltip={toolTipContent} />
      </GridItem>
      <GridItem span={12}>
        <Flex>
          <FlexItem style={{ marginRight: '60px' }}>
            <Flex direction={{ default: 'column' }}>
              <h3><b>{__('Versions to compare')}</b></h3>
              <FlexItem>
                <Flex>
                  <FlexItem style={{ marginRight: '10px' }}>
                    <SimpleSelect
                      placeholder={__('Select an option')}
                      initialOptions={versionOptions(filteredVersionsFirstSelect, versionOne)}
                      onSelect={(_event, selection) => setVersionOne(selection)}
                      isDisabled={!filteredVersionsFirstSelect?.length}
                      toggleProps={{ ouiaId: 'select-version-one', 'aria-label': 'Select version one' }}
                    />
                  </FlexItem>
                  <FlexItem>
                    <Content style={{ marginRight: '10px' }}>
                      <Content ouiaId="to-text" component={ContentVariants.h4}>{__('to')}</Content>
                    </Content>
                  </FlexItem>
                  <FlexItem>
                    <SimpleSelect
                      placeholder={__('Select an option')}
                      initialOptions={versionOptions(filteredVersionsSecondSelect, versionTwo)}
                      onSelect={(_event, selection) => setVersionTwo(selection)}
                      isDisabled={!filteredVersionsSecondSelect?.length}
                      toggleProps={{ ouiaId: 'select-version-two', 'aria-label': 'Select version two' }}
                    />
                  </FlexItem>
                </Flex>
              </FlexItem>
            </Flex>
          </FlexItem >
          <FlexItem className="border-left" style={{ paddingLeft: '60px' }}>
            <Flex direction={{ default: 'column' }}>
              <h3><b>{__('View by')}</b></h3>
              <FlexItem style={{ marginRight: '10px' }}>
                <SimpleSelect
                  placeholder={__('Select an option')}
                  initialOptions={viewByOptions}
                  onSelect={(_event, selection) => setSelectedViewBy(selection)}
                  isDisabled={!(filteredVersionsFirstSelect?.length
                    && filteredVersionsSecondSelect?.length)}
                  toggleProps={{ ouiaId: 'select-view-by', 'aria-label': 'Select view by' }}
                />
              </FlexItem>
            </Flex>
          </FlexItem >
        </Flex >
      </GridItem>
    </Grid>
  );
};

CVVersionCompareHeader.propTypes = {
  versionOne: PropTypes.string.isRequired,
  versionTwo: PropTypes.string.isRequired,
  cvId: PropTypes.number.isRequired,
  setVersionOne: PropTypes.func.isRequired,
  setVersionTwo: PropTypes.func.isRequired,
  selectedViewBy: PropTypes.string.isRequired,
  setSelectedViewBy: PropTypes.func.isRequired,
};
export default CVVersionCompareHeader;
